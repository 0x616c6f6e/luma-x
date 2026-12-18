import Foundation
import NetworkExtension
#if canImport(MihomoCore)
import MihomoCore
#endif

/// NEPacketTunnelProvider hosting mihomo inside iOS's 50 MiB extension sandbox.
final class PacketTunnelProvider: NEPacketTunnelProvider {
    private static let appGroupIdentifier = "group.a0e6205eb7e27324.1"
    private static let runtimeConfigFileName = "runtime.yaml"

    private var containerURL: URL?
    private var configURL: URL?

    override func startTunnel(
        options: [String: NSObject]?,
        completionHandler: @escaping (Error?) -> Void
    ) {
        guard let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier
        ) else {
            completionHandler(NSError(
                domain: "com.lumax.app.PacketTunnel",
                code: 1001,
                userInfo: [NSLocalizedDescriptionKey: "App Group container unavailable"]
            ))
            return
        }

        let configURL = containerURL.appendingPathComponent(Self.runtimeConfigFileName)
        guard FileManager.default.fileExists(atPath: configURL.path) else {
            completionHandler(NSError(
                domain: "com.lumax.app.PacketTunnel",
                code: 1002,
                userInfo: [NSLocalizedDescriptionKey: "runtime.yaml not found in App Group"]
            ))
            return
        }

        self.containerURL = containerURL
        self.configURL = configURL

        let settings = buildNetworkSettings()
        setTunnelNetworkSettings(settings) { [weak self] error in
            if let error = error {
                completionHandler(error)
                return
            }

            guard let self = self else {
                completionHandler(nil)
                return
            }

            let tunFd = self.resolveTunnelFileDescriptor()
            #if canImport(MihomoCore)
            var coreError: NSError?
            CoreStart(containerURL.path, configURL.path, Int(tunFd), &coreError)
            if let coreError = coreError {
                completionHandler(coreError)
                return
            }
            #else
            _ = tunFd
            #endif

            completionHandler(nil)
        }
    }

    override func stopTunnel(
        with reason: NEProviderStopReason,
        completionHandler: @escaping () -> Void
    ) {
        #if canImport(MihomoCore)
        var coreError: NSError?
        CoreStop(&coreError)
        #endif
        completionHandler()
    }

    override func handleAppMessage(
        _ messageData: Data,
        completionHandler: ((Data?) -> Void)?
    ) {
        let command = String(data: messageData, encoding: .utf8)
        if command == "reload", let configURL = configURL {
            #if canImport(MihomoCore)
            var coreError: NSError?
            CoreReload(configURL.path, &coreError)
            if let coreError = coreError {
                completionHandler?(Data(coreError.localizedDescription.utf8))
                return
            }
            #endif
            completionHandler?(Data("ok".utf8))
            return
        }
        completionHandler?(nil)
    }

    /// Resolves the active `utun` file descriptor managed by `packetFlow`.
    private func resolveTunnelFileDescriptor() -> Int32 {
        if let fd = packetFlow.value(forKeyPath: "socket.fileDescriptor") as? Int32, fd > 0 {
            return fd
        }
        var ctlInfo = ctl_info()
        withUnsafeMutablePointer(to: &ctlInfo.ctl_name) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 96) { cstr in
                _ = strcpy(cstr, "com.apple.net.utun_control")
            }
        }
        for fd: Int32 in 0...1024 {
            var addr = sockaddr_ctl()
            var len = socklen_t(MemoryLayout<sockaddr_ctl>.size)
            let ret = withUnsafeMutablePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    getpeername(fd, $0, &len)
                }
            }
            if ret == 0 && addr.sc_family == AF_SYSTEM {
                return fd
            }
        }
        return -1
    }

    private func buildNetworkSettings() -> NEPacketTunnelNetworkSettings {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "198.18.0.1")
        settings.mtu = 4064

        let ipv4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.0.0"])
        ipv4.includedRoutes = [NEIPv4Route.default()]
        settings.ipv4Settings = ipv4

        let dns = NEDNSSettings(servers: ["198.18.0.2"])
        dns.matchDomains = [""]
        settings.dnsSettings = dns

        return settings
    }
}
