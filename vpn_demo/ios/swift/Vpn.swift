import Combine
import Foundation
import NetworkExtension

typealias VPNStatusCallback = @MainActor () -> Void

@MainActor
class VPNManager {
    static let shared = VPNManager()

    var vpn: NETunnelProviderManager?
    private var cancellable: Cancellable?
    private var statusObserver: VPNStatusCallback?

    private func packetTunnelId() -> String {
        return "net.yuandev.vpndemo.tunnel"
    }

    private func appGroupId() -> String {
        return "group.net.yuandev.vpndemo"
    }

    init() {
        cancellable = NotificationCenter.default.publisher(for: .NEVPNStatusDidChange)
            .sink(receiveValue: { noti in
                if let session = noti.object as? NETunnelProviderSession {
                    if session == self.vpn?.connection {
                        self.runStatusObserver()
                    }
                }
            })
    }

    private func runStatusObserver() {
        statusObserver?()
    }

    func registerStatusObserver(_ observer: @escaping VPNStatusCallback) {
        statusObserver = observer
    }

    func unregisterStatusObserver() {
        statusObserver = nil
    }

    private func findVpn() async throws -> NETunnelProviderManager? {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        for vpn in managers {
            if let conf = vpn.protocolConfiguration as? NETunnelProviderProtocol {
                if conf.providerBundleIdentifier == packetTunnelId() {
                    return vpn
                }
            }
        }
        return nil
    }

    private func newVpn() -> NETunnelProviderManager {
        let vpn = NETunnelProviderManager()
        let conf = NETunnelProviderProtocol()
        conf.providerBundleIdentifier = packetTunnelId()
        conf.serverAddress = "VPN Demo"
        conf.username = "VPN Demo"

        vpn.protocolConfiguration = conf
        vpn.localizedDescription = "VPN Demo"
        return vpn
    }

    func refreshVpn() async -> RefreshVpnResult {
        do {
            if let vpn = try await findVpn() {
                self.vpn = vpn
            } else {
                vpn = newVpn()
                await saveVpn(vpn: vpn!)
            }
            return .installed
        } catch {
            return .notInstalled
        }
    }

    func readStatus() -> NEVPNStatus? {
        return VPNManager.shared.vpn?.connection.status
    }

    func startVpn() async -> RefreshVpnResult {
        do {
            let installed = await refreshVpn()
            if installed != .installed {
                return installed
            }
            if let vpn = vpn {
                await saveVpn(vpn: vpn)
                if let session = vpn.connection as? NETunnelProviderSession {
                    try session.startTunnel()
                    return .installed
                } else {
                    return .notInstalled
                }
            } else {
                return .notInstalled
            }
        } catch {
            return .notInstalled
        }
    }

    func stopVpn() async -> RefreshVpnResult {
        if vpn == nil {
            vpn = try? await findVpn()
        }
        guard let vpn = vpn else {
            return .notInstalled
        }
        switch vpn.connection.status {
        case .connected, .connecting, .reasserting:
            if let session = vpn.connection as? NETunnelProviderSession {
                session.stopTunnel()
            }
        case .disconnected:
            runStatusObserver()
        default:
            break
        }
        return .installed
    }

    private func saveVpn(vpn: NETunnelProviderManager) async {
        vpn.isEnabled = true
        if let conf = vpn.protocolConfiguration as? NETunnelProviderProtocol {
            conf.includeAllNetworks = false
            conf.excludeLocalNetworks = true
        }
        vpn.protocolConfiguration?.disconnectOnSleep = false
        do {
            try await vpn.saveToPreferences()
            try await vpn.loadFromPreferences()
        } catch {}
    }
}
