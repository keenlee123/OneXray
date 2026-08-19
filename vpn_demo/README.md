# OneXray VPN Demo (Android & iOS)

这是一个从 [OneXray](https://github.com/OneXray/OneXray) 项目中拆分而来的独立 **VPN 功能 Demo**。

本 Demo 演示了如何在 **Android** 和 **iOS** 平台上：
1. **加载与配置规则文件** (Xray JSON 路由与 Outbound 配置规则 + TUN 网卡设置)
2. **启动 VPN** (`startVpn`)
3. **暂停 / 停止 VPN** (`stopVpn`)
4. **实时监听与展示 VPN 状态** (`VpnStatus`: 已断开/暂停、连接中、已连接、断开中)

---

## 目录结构

```text
vpn_demo/
├── README.md                           # 本说明文件
├── pubspec.yaml                        # Flutter 项目依赖配置
├── lib/
│   ├── main.dart                       # 应用程序 UI，包含状态卡片、启动/停止按钮、规则文件编辑器和日志面板
│   ├── vpn_service.dart                # Dart 侧 VPN 业务控制器与 Pigeon 消息通道接口
│   ├── config_manager.dart             # 规则文件生成与格式化工具
│   └── pigeon/
│       ├── messages.g.dart             # Pigeon 生成的 Dart 通信桥接代码
│       └── model.dart                  # StartVpnRequest、TunJson 等核心通信数据模型
├── android/                            # Android 原生应用与 VpnService 模块
│   └── app/src/main/
│       ├── AndroidManifest.xml         # 声明 BIND_VPN_SERVICE 及前台服务权限
│       └── kotlin/net/yuandev/vpndemo/
│           ├── MainActivity.kt         # Flutter Activity 与 BridgeHostApi 实现
│           ├── pigeon/Messages.g.kt    # Kotlin Pigeon 桥接代码
│           └── vpn/
│               ├── OneVpnService.kt    # 原生 Android VpnService 实现，负责 TUN 建立与 libXray 调用
│               └── VpnController.kt    # VPN 服务启动/停止与网络接口检测工具
└── ios/                                # iOS 原生应用与 PacketTunnel Extension 模块
    ├── Runner/
    │   ├── AppDelegate.swift           # iOS 应用入口，注册 BridgeHostApi
    │   ├── Info.plist                  # Runner 属性配置
    │   └── Runner.entitlements         # NetworkExtension 及 App Group 权限声明
    ├── tunnel/
    │   ├── PacketTunnelProvider.swift  # Network Extension 隧道服务实现
    │   ├── Info.plist                  # 扩展声明
    │   └── tunnel.entitlements         # 扩展包权限声明
    └── swift/
        ├── Vpn.swift                   # NETunnelProviderManager 管理器
        └── HostApi.swift               # iOS 原生 BridgeHostApi 实现
```

---

## 核心流程说明

### 1. 规则配置文件与 TUN 参数准备
应用将用户在界面编辑的 Xray JSON 配置规则以及 TUN 网卡设置（如 IPv4 DNS、IPv6 开关等）打包写入 `StartVpnRequest` 并保存为运行配置文件 `start.json`。

### 2. 启动 VPN (`startVpn`)
- **Android**:
  1. 检查 `VpnService.prepare(context)` 获取用户授权；
  2. 启动前台服务 `OneVpnService`；
  3. `OneVpnService` 建立 TUN 网卡接口并将其文件描述符 (`fd`) 传给原生 `libXray` 核心；
  4. 启动成功后，通过 Broadcast 广播通知 MainActivity 并回调 Dart 侧 `vpnStatusChanged(CONNECTED)`。
- **iOS**:
  1. 通过 `NETunnelProviderManager` 加载或创建 Network Extension 配置；
  2. 调用 `session.startTunnel()` 启动 `PacketTunnelProvider`；
  3. 扩展程序读取共享 App Group 目录下的 `start.json`，配置网络隧道并运行 `libXray`；
  4. 通过 `NEVPNStatusDidChange` 通知实时将状态更新回调给 Dart 侧。

### 3. 暂停 / 停止 VPN (`stopVpn`)
- 调用原生 stopVpn 接口，优雅停止 `libXray` 核心进程，关闭 TUN 网卡并解除前台服务，更新 VPN 状态为 `DISCONNECTED`。

### 4. VPN 状态更新 (`vpnStatusChanged`)
应用通过 Pigeon 双向通信接口（`BridgeFlutterApi`）监听原生状态改变通知，实时在 UI 上呈现：
- 🔴 **Disconnected (已断开 / 暂停)**
- 🟠 **Connecting (正在连接...)**
- 🟢 **Connected (已连接)**
- 🟡 **Disconnecting (正在断开...)**

---

## 如何运行

### 前置准备
确保你的开发环境中已安装并配置好：
- Flutter SDK (>= 3.13.0)
- Android SDK / NDK (Android 运行环境)
- Xcode (iOS 运行环境)

---

### Android 上运行

1. 打开终端，进入 `vpn_demo` 目录：
   ```bash
   cd vpn_demo
   flutter pub get
   ```

2. 确保已连接 Android 设备或启动 Android 模拟器，然后运行：
   ```bash
   flutter run -d android
   ```

3. **权限提示**: 第一次点击 “启动 VPN” 时，系统会弹出请求 VPN 权限的对话框，请点击 “同意” 或 “确定”。

---

### iOS 上运行

> **注意**: iOS 系统启动真正的 NetworkExtension (VPN) 需要：
> 1. Apple Developer 开发者账号；
> 2. 配置带 `NetworkExtension` 和 `App Group` 权限的 Provisioning Profile；
> 3. Bundle Identifier (Demo 默认主应用为 `net.yuandev.vpndemo`，隧道扩展为 `net.yuandev.vpndemo.tunnel`)；
> 4. App Group 标识符 (默认 `group.net.yuandev.vpndemo`)。

1. 进入 `vpn_demo/ios` 安装 Pod 依赖（如有需要）：
   ```bash
   cd vpn_demo/ios
   pod install
   ```

2. 在 Xcode 中打开 `vpn_demo/ios/Runner.xcworkspace`：
   ```bash
   open Runner.xcworkspace
   ```

3. 在 Xcode 侧边栏中为 **Runner** target 和 **tunnel** target 设置对应的 **Signing & Capabilities** (选择你的开发团队并确保 App Groups 与 Network Extension 勾选无误)。

4. 在终端或 Xcode 中运行 iOS 应用：
   ```bash
   flutter run -d ios
   ```

---

## 演示功能与界面操作

- **启动 VPN**: 点击绿色的 “启动 VPN” 按钮，应用会将当前文本框中的 Xray JSON 规则文件写入运行路径，并启动原生 VPN 服务。
- **暂停 / 停止 VPN**: 点击红色的 “暂停 / 停止 VPN” 按钮，原生 VPN 服务将立即断开并释放网络接口。
- **规则文件切换**: 点击编辑卡片右上角的菜单图标，可一键在 “代理+路由规则” 与 “直连路由规则” 预设之间快速切换，或直接在文本框中编辑自定义 Xray JSON。
- **权限检查**: 点击底部 “检查 / 请求系统 VPN 权限” 按钮查看当前平台授权状态。
- **状态与日志**: 状态卡片实时显示当前连接状态，日志控制台记录每次启动、断开和状态变动的详细时间戳日志。
