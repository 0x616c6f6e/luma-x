// Package core provides a gomobile-compatible, memory-conscious bridge over
// github.com/metacubex/mihomo for iOS NEPacketTunnelProvider and cross-platform clients.
package core

import (
	"errors"
	"fmt"
	"os"
	"runtime"
	"runtime/debug"
	"sync"

	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub/executor"
)

const (
	// DefaultIOSMemoryLimitBytes keeps the Go heap comfortably below iOS's
	// 50 MiB NEPacketTunnelProvider jetsam limit.
	DefaultIOSMemoryLimitBytes int64 = 30 * 1024 * 1024
	DefaultIOSGCPercent        int   = 20
)

var (
	mu      sync.Mutex
	running bool
	lastFd  int
)

// ApplyMemoryProfile tunes Go runtime memory limits for constrained environments
// such as iOS NetworkExtension.
func ApplyMemoryProfile(limitBytes int64, gcPercent int) {
	if limitBytes > 0 {
		debug.SetMemoryLimit(limitBytes)
	}
	if gcPercent > 0 {
		debug.SetGCPercent(gcPercent)
	}
}

// Version returns the embedded mihomo kernel version.
func Version() string {
	return constant.Version
}

// ValidateConfig parses a Clash/mihomo YAML string without starting the engine.
func ValidateConfig(yamlContent string) error {
	if yamlContent == "" {
		return errors.New("yamlContent must not be empty")
	}
	_, err := executor.ParseWithBytes([]byte(yamlContent))
	return err
}

// Start launches the mihomo core using the given home directory, config path,
// and optional TUN file descriptor (tunFd > 0 on iOS NEPacketTunnelProvider).
func Start(homeDir string, configPath string, tunFd int) error {
	mu.Lock()
	defer mu.Unlock()

	if running {
		return errors.New("mihomo core is already running")
	}
	if configPath == "" {
		return errors.New("configPath must not be empty")
	}

	ApplyMemoryProfile(DefaultIOSMemoryLimitBytes, DefaultIOSGCPercent)

	if homeDir != "" {
		constant.SetHomeDir(homeDir)
	}
	constant.SetConfig(configPath)

	raw, err := os.ReadFile(configPath)
	if err != nil {
		return fmt.Errorf("read config %s: %w", configPath, err)
	}

	cfg, err := executor.ParseWithBytes(raw)
	if err != nil {
		return fmt.Errorf("parse mihomo config: %w", err)
	}

	if tunFd > 0 {
		cfg.General.Tun.Enable = true
		cfg.General.Tun.FileDescriptor = tunFd
		cfg.General.Tun.AutoRoute = false
		cfg.General.Tun.AutoDetectInterface = false
	}

	executor.ApplyConfig(cfg, true)
	lastFd = tunFd
	running = true
	return nil
}

// Reload hot-reloads an updated runtime.yaml while preserving the active TUN fd.
func Reload(configPath string) error {
	mu.Lock()
	defer mu.Unlock()

	if !running {
		return errors.New("mihomo core is not running")
	}
	if configPath == "" {
		return errors.New("configPath must not be empty")
	}

	raw, err := os.ReadFile(configPath)
	if err != nil {
		return fmt.Errorf("read config %s: %w", configPath, err)
	}

	cfg, err := executor.ParseWithBytes(raw)
	if err != nil {
		return fmt.Errorf("parse mihomo config: %w", err)
	}

	if lastFd > 0 {
		cfg.General.Tun.Enable = true
		cfg.General.Tun.FileDescriptor = lastFd
		cfg.General.Tun.AutoRoute = false
		cfg.General.Tun.AutoDetectInterface = false
	}

	executor.ApplyConfig(cfg, true)
	return nil
}

// Stop shuts down the running mihomo instance and releases memory aggressively.
func Stop() error {
	mu.Lock()
	defer mu.Unlock()

	if !running {
		return nil
	}
	executor.Shutdown()
	running = false
	lastFd = 0
	runtime.GC()
	debug.FreeOSMemory()
	return nil
}

// IsRunning reports whether the proxy core is currently active.
func IsRunning() bool {
	mu.Lock()
	defer mu.Unlock()
	return running
}

// GetMemoryBytes returns current Go heap allocation in bytes for UI monitoring.
func GetMemoryBytes() int64 {
	var stats runtime.MemStats
	runtime.ReadMemStats(&stats)
	return int64(stats.Alloc)
}
