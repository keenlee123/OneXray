import Foundation
import LibXray

#if os(iOS)
import Flutter
#elseif os(macOS)
import FlutterMacOS
#else
#error("Unsupported platform.")
#endif

@MainActor
final class AppHostApi: BridgeHostApi {
    private let flutterApi: BridgeFlutterApi

    init(flutterApi: BridgeFlutterApi) {
        self.flutterApi = flutterApi
    }

    func getTunFilesDir(completion: @escaping (Result<String, Error>) -> Void) {
        if let groupUrl = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.net.yuandev.vpndemo") {
            completion(.success(groupUrl.path))
        } else {
            let doc = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path ?? ""
            completion(.success(doc))
        }
    }

    func readVpnStatus(completion: @escaping (Result<NativeVpnCommandResult, Error>) -> Void) {
        Task {
            let installed = await VPNManager.shared.refreshVpn()
            flutterApi.refreshVpn(result: installed) { _ in }
            self.sendVpnStatus()
            completion(.success(NativeVpnCommandResult(
                state: .success,
                permission: PlatformPermissionResult(kind: .none, state: .granted)
            )))
        }
    }

    func startVpn(completion: @escaping (Result<NativeVpnCommandResult, Error>) -> Void) {
        Task {
            let installed = await VPNManager.shared.startVpn()
            completion(.success(NativeVpnCommandResult(
                state: installed == .installed ? .success : .failed,
                permission: PlatformPermissionResult(kind: .none, state: .granted)
            )))
        }
    }

    func stopVpn(completion: @escaping (Result<NativeVpnCommandResult, Error>) -> Void) {
        Task {
            let installed = await VPNManager.shared.stopVpn()
            completion(.success(NativeVpnCommandResult(
                state: installed == .installed ? .success : .failed,
                permission: PlatformPermissionResult(kind: .none, state: .granted)
            )))
        }
    }

    func invoke(requestJson: String, completion: @escaping (Result<String, Error>) -> Void) {
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                requestJson.withCString { p in
                    let p0 = UnsafeMutablePointer(mutating: p)
                    if let res = CGoInvoke(p0) {
                        let text = String(cString: res)
                        CGoFree(res)
                        return Result<String, Error>.success(text)
                    } else {
                        return Result<String, Error>.failure(PigeonError(code: "cgo-failed", message: "CGoInvoke returned null", details: nil))
                    }
                }
            }.value
            completion(result)
        }
    }

    func queryPlatformPermission(completion: @escaping (Result<PlatformPermissionResult, Error>) -> Void) {
        completion(.success(PlatformPermissionResult(kind: .none, state: .granted)))
    }

    func requestPlatformPermission(completion: @escaping (Result<PlatformPermissionResult, Error>) -> Void) {
        completion(.success(PlatformPermissionResult(kind: .none, state: .granted)))
    }

    private func sendVpnStatus() {
        if let status = VPNManager.shared.readStatus() {
            var vpnStatus: VpnStatus = .disconnected
            switch status {
            case .disconnecting: vpnStatus = .disconnecting
            case .disconnected, .invalid: vpnStatus = .disconnected
            case .connecting: vpnStatus = .connecting
            case .connected: vpnStatus = .connected
            @unknown default: vpnStatus = .disconnected
            }
            flutterApi.vpnStatusChanged(status: vpnStatus) { _ in }
        }
    }
}
