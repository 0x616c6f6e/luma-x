import Flutter
import Foundation
import NetworkExtension

/// Bridges Flutter MethodChannel (`com.lumax.app/vpn`) calls to iOS
/// `NETunnelProviderManager` and writes `runtime.yaml` to the shared App Group.
final class VPNManager {
    static let shared = VPNManager()

    static let methodChannelName = "com.lumax.app/vpn"
    static let tunnelBundleIdentifier = "com.xz6.8cT9Q.PacketTunnel"
    static let appGroupIdentifier = "group.a0e6205eb7e27324.1"
    static let runtimeConfigFileName = "runtime.yaml"

    private var manager: NETunnelProviderManager?

    private init() {}

    func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(
            name: Self.methodChannelName,
            binaryMessenger: messenger
        )
        channel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { return }
            switch call.method {
            case "start":
                guard let args = call.arguments as? [String: Any],
                      let runtimeYaml = args["runtimeYaml"] as? String else {
                    result(FlutterError(
                        code: "INVALID_ARGS",
                        message: "Missing runtimeYaml",
                        details: nil
                    ))
                    return
                }
                self.startTunnel(runtimeYaml: runtimeYaml) { error in
                    if let error = error {
                        result(FlutterError(
                            code: "START_FAILED",
                            message: error.localizedDescription,
                            details: nil
                        ))
                    } else {
                        result(nil)
                    }
                }
            case "stop":
                self.stopTunnel()
                result(nil)
            case "reload":
                guard let args = call.arguments as? [String: Any],
                      let runtimeYaml = args["runtimeYaml"] as? String else {
                    result(FlutterError(
                        code: "INVALID_ARGS",
                        message: "Missing runtimeYaml",
                        details: nil
                    ))
                    return
                }
                self.reloadTunnel(runtimeYaml: runtimeYaml) { error in
                    if let error = error {
                        result(FlutterError(
                            code: "RELOAD_FAILED",
                            message: error.localizedDescription,
                            details: nil
                        ))
                    } else {
                        result(nil)
                    }
                }
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }

    private func writeRuntimeConfig(_ runtimeYaml: String) throws -> URL {
        guard let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier
        ) else {
            throw NSError(
                domain: Self.tunnelBundleIdentifier,
                code: 1001,
                userInfo: [NSLocalizedDescriptionKey: "App Group container unavailable (\(Self.appGroupIdentifier))"]
            )
        }
        let configURL = containerURL.appendingPathComponent(Self.runtimeConfigFileName)
        try runtimeYaml.write(to: configURL, atomically: true, encoding: .utf8)
        return configURL
    }

    func loadOrCreateManager(completion: @escaping (Result<NETunnelProviderManager, Error>) -> Void) {
        NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
            if let error = error {
                completion(.failure(error))
                return
            }

            let target = managers?.first(where: {
                ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == Self.tunnelBundleIdentifier
            }) ?? NETunnelProviderManager()

            let proto = NETunnelProviderProtocol()
            proto.providerBundleIdentifier = Self.tunnelBundleIdentifier
            proto.serverAddress = "Luma-X"

            target.protocolConfiguration = proto
            target.localizedDescription = "Luma-X"
            target.isEnabled = true

            target.saveToPreferences { saveError in
                if let saveError = saveError {
                    completion(.failure(saveError))
                    return
                }
                target.loadFromPreferences { reloadError in
                    if let reloadError = reloadError {
                        completion(.failure(reloadError))
                        return
                    }
                    self?.manager = target
                    completion(.success(target))
                }
            }
        }
    }

    func startTunnel(runtimeYaml: String, completion: @escaping (Error?) -> Void) {
        do {
            _ = try writeRuntimeConfig(runtimeYaml)
        } catch {
            completion(error)
            return
        }

        loadOrCreateManager { result in
            switch result {
            case .failure(let error):
                completion(error)
            case .success(let manager):
                do {
                    try manager.connection.startVPNTunnel()
                    completion(nil)
                } catch {
                    completion(error)
                }
            }
        }
    }

    func reloadTunnel(runtimeYaml: String, completion: @escaping (Error?) -> Void) {
        do {
            _ = try writeRuntimeConfig(runtimeYaml)
        } catch {
            completion(error)
            return
        }

        guard let session = manager?.connection as? NETunnelProviderSession else {
            completion(nil)
            return
        }
        do {
            try session.sendProviderMessage(Data("reload".utf8)) { _ in
                completion(nil)
            }
        } catch {
            completion(error)
        }
    }

    func stopTunnel() {
        manager?.connection.stopVPNTunnel()
    }
}
