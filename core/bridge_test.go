package core

import (
	"os"
	"path/filepath"
	"testing"
)

const sampleMihomoYAML = `
mode: rule
log-level: silent
proxies: []
proxy-groups:
  - name: PROXY
    type: select
    proxies:
      - DIRECT
rules:
  - DOMAIN-SUFFIX,example.com,DIRECT
  - MATCH,PROXY
`

func TestVersionAndValidateConfig(t *testing.T) {
	if Version() == "" {
		t.Fatal("expected non-empty mihomo version")
	}
	if err := ValidateConfig(sampleMihomoYAML); err != nil {
		t.Fatalf("expected valid config to pass, got: %v", err)
	}
	if err := ValidateConfig("not: [valid: yaml"); err == nil {
		t.Fatal("expected malformed YAML to fail validation")
	}
}

func TestBridgeLifecycleWithMihomo(t *testing.T) {
	if IsRunning() {
		t.Fatal("expected core to be stopped initially")
	}

	tmpDir := t.TempDir()
	cfgPath := filepath.Join(tmpDir, "runtime.yaml")
	if err := os.WriteFile(cfgPath, []byte(sampleMihomoYAML), 0o600); err != nil {
		t.Fatalf("write temp config: %v", err)
	}

	if err := Start(tmpDir, cfgPath, 0); err != nil {
		t.Fatalf("unexpected error on Start: %v", err)
	}
	if !IsRunning() {
		t.Fatal("expected core to be running after Start")
	}
	if err := Reload(cfgPath); err != nil {
		t.Fatalf("unexpected error on Reload: %v", err)
	}
	if GetMemoryBytes() <= 0 {
		t.Fatal("expected positive heap allocation bytes")
	}

	if err := Stop(); err != nil {
		t.Fatalf("unexpected error on Stop: %v", err)
	}
	if IsRunning() {
		t.Fatal("expected core to be stopped after Stop")
	}
}
