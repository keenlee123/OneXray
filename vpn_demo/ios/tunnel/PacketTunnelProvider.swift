import Foundation
import LibXray
import NetworkExtension

final class PacketTunnelProvider: NEPacketTunnelProvider, @unchecked Sendable {

    private var tunnelFileDescriptor: Int32? {
        var ctlInfo = ctl_info()
        withUnsafeMutablePointer(to: &ctlInfo.ctl_name) {
            $0.withMemoryRebound(to: CChar.self, capacity: MemoryLayout.size(ofValue: $0.pointee)) {
                _ = strcpy($0, "com.apple.net.utun_control")
            }
        }
        for fd: Int32 in 0 ... 1024 {
            var addr = sockaddr_ctl()
            var ret: Int32 = -1
            var len = socklen_t(MemoryLayout.size(ofValue: addr))
            withUnsafeMutablePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    ret = getpeername(fd, $0, &len)
                }
            }
            if ret != 0 || addr.sc_family != AF_SYSTEM { continue }
            if ctlInfo.ctl_id == 0 {
                ret = ioctl(fd, CTLIOCGINFO, &ctlInfo)
                if ret != 0 { continue }
            }
            if addr.sc_id == ctlInfo.ctl_id {
                return fd
            }
        }
        return nil
    }

    override func startTunnel(
        options: [String: NSObject]? = nil,
        completionHandler: @escaping @Sendable (Error?) -> Void
    ) {
        Task {
            do {
                let ipv4 = NEIPv4Settings(addresses: ["192.168.20.2"], subnetMasks: ["255.255.255.0"])
                ipv4.includedRoutes = [NEIPv4Route.default()]

                let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
                settings.ipv4Settings = ipv4
                settings.mtu = 1500
                settings.dnsSettings = NEDNSSettings(servers: ["1.1.1.1"])

                try await setTunnelNetworkSettings(settings)

                // Read start.json from App Group Directory
                if let groupUrl = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.net.yuandev.vpndemo") {
                    let startFile = groupUrl.appendingPathComponent("run").appendingPathComponent("start.json")
                    if let data = try? Data(contentsOf: startFile),
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let coreInvokeText = json["coreInvokeText"] as? String {
                        try await startXray(coreInvokeText)
                    }
                }
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason) async {
        stopXray()
    }

    private func patchRuntimeEnv(requestJson: String, fd: Int32) -> String {
        guard let data = requestJson.data(using: .utf8),
              var reqDict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              var payload = reqDict["payload"] as? [String: Any],
              let xrayJsonStr = payload["xrayJson"] as? String,
              let xrayData = xrayJsonStr.data(using: .utf8),
              var xrayDict = (try? JSONSerialization.jsonObject(with: xrayData)) as? [String: Any]
        else {
            return requestJson
        }

        var env = (xrayDict["env"] as? [String: Any]) ?? [:]
        env["tunFd"] = "\(fd)"
        xrayDict["env"] = env

        if let updatedXrayData = try? JSONSerialization.data(withJSONObject: xrayDict),
           let updatedXrayStr = String(data: updatedXrayData, encoding: .utf8) {
            payload["xrayJson"] = updatedXrayStr
            reqDict["payload"] = payload
            if let updatedReqData = try? JSONSerialization.data(withJSONObject: reqDict),
               let updatedReqStr = String(data: updatedReqData, encoding: .utf8) {
                return updatedReqStr
            }
        }
        return requestJson
    }

    private func startXray(_ requestJson: String) async throws {
        guard let fd = self.tunnelFileDescriptor else { return }
        let patchedText = patchRuntimeEnv(requestJson: requestJson, fd: fd)
        patchedText.withCString { p in
            let p0 = UnsafeMutablePointer(mutating: p)
            if let res = CGoInvoke(p0) {
                CGoFree(res)
            }
        }
    }

    private func stopXray() {
        let stopJson = "{\"apiVersion\":2,\"method\":\"stopXray\"}"
        stopJson.withCString { p in
            let p0 = UnsafeMutablePointer(mutating: p)
            if let res = CGoInvoke(p0) {
                CGoFree(res)
            }
        }
    }
}
