import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:vpn_demo/config_manager.dart';
import 'package:vpn_demo/pigeon/messages.g.dart';
import 'package:vpn_demo/pigeon/model.dart';
import 'package:vpn_demo/vpn_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VpnDemoApp());
}

class VpnDemoApp extends StatelessWidget {
  const VpnDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VPN Demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
      ),
      home: const VpnDemoHomePage(),
    );
  }
}

class VpnDemoHomePage extends StatefulWidget {
  const VpnDemoHomePage({super.key});

  @override
  State<VpnDemoHomePage> createState() => _VpnDemoHomePageState();
}

class _VpnDemoHomePageState extends State<VpnDemoHomePage> {
  late final TextEditingController _configTextController;
  final TextEditingController _dnsController = TextEditingController(text: "1.1.1.1");
  bool _enableIPv6 = false;

  VpnStatus _status = VpnStatus.disconnected;
  final List<String> _logs = [];

  @override
  void initState() {
    super.initState();
    _configTextController = TextEditingController(
      text: _formatJson(ConfigManager.defaultSampleRuleConfig),
    );

    DemoVpnService.instance.init();
    DemoVpnService.instance.statusStream.listen((status) {
      if (mounted) {
        setState(() {
          _status = status;
        });
        _addLog('VPN Status Changed: ${_statusName(status)}');
      }
    });

    _queryStatus();
  }

  @override
  void dispose() {
    _configTextController.dispose();
    _dnsController.dispose();
    super.dispose();
  }

  void _addLog(String msg) {
    final timestamp = DateTime.now().toIso8601String().substring(11, 19);
    setState(() {
      _logs.insert(0, '[$timestamp] $msg');
      if (_logs.length > 50) _logs.removeLast();
    });
  }

  String _formatJson(String raw) {
    try {
      final object = jsonDecode(raw);
      return const JsonEncoder.withIndent('  ').convert(object);
    } catch (_) {
      return raw;
    }
  }

  String _statusName(VpnStatus status) {
    switch (status) {
      case VpnStatus.connected:
        return 'Connected (已连接)';
      case VpnStatus.connecting:
        return 'Connecting (正在连接...)';
      case VpnStatus.disconnecting:
        return 'Disconnecting (正在断开...)';
      case VpnStatus.disconnected:
        return 'Disconnected (已断开 / 暂停)';
    }
  }

  Color _statusColor(VpnStatus status) {
    switch (status) {
      case VpnStatus.connected:
        return Colors.green;
      case VpnStatus.connecting:
        return Colors.orange;
      case VpnStatus.disconnecting:
        return Colors.amber;
      case VpnStatus.disconnected:
        return Colors.redAccent;
    }
  }

  Future<void> _queryStatus() async {
    _addLog('Querying VPN status...');
    final result = await DemoVpnService.instance.queryStatus();
    _addLog('Query Result: state=${result.state}, msg=${result.message ?? "none"}');
  }

  Future<void> _startVpn() async {
    _addLog('Starting VPN...');
    final rawConfig = _configTextController.text.trim();
    if (rawConfig.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Config file content cannot be empty.')),
      );
      return;
    }

    try {
      jsonDecode(rawConfig);
    } catch (e) {
      _addLog('Invalid JSON config error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Invalid Rule JSON format: $e')),
      );
      return;
    }

    final tun = TunJson(
      tunDnsIPv4: _dnsController.text.trim(),
      enableIPv6: _enableIPv6,
    );

    final res = await DemoVpnService.instance.startVpn(
      xrayRuleJson: rawConfig,
      tunSettings: tun,
    );

    _addLog('Start VPN Result: ${res.state}${res.message != null ? " (${res.message})" : ""}');
  }

  Future<void> _stopVpn() async {
    _addLog('Stopping/Pausing VPN...');
    final res = await DemoVpnService.instance.stopVpn();
    _addLog('Stop VPN Result: ${res.state}');
  }

  Future<void> _checkPermission() async {
    _addLog('Checking Platform Permission...');
    final perm = await DemoVpnService.instance.queryPermission();
    _addLog('Permission state: ${perm.state}, kind: ${perm.kind}');
    if (perm.state != PlatformPermissionState.granted) {
      final req = await DemoVpnService.instance.requestPermission();
      _addLog('Request Permission result: ${req.state}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('VPN Demo (Android & iOS)'),
        elevation: 2,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh Status',
            onPressed: _queryStatus,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status Card
            Card(
              elevation: 3,
              color: _statusColor(_status).withAlpha(30),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: _statusColor(_status), width: 1.5),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _status == VpnStatus.connected
                              ? Icons.shield
                              : Icons.shield_outlined,
                          color: _statusColor(_status),
                          size: 32,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _statusName(_status),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: _statusColor(_status),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        ElevatedButton.icon(
                          onPressed: _status == VpnStatus.connected || _status == VpnStatus.connecting
                              ? null
                              : _startVpn,
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('启动 VPN'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: _status == VpnStatus.disconnected || _status == VpnStatus.disconnecting
                              ? null
                              : _stopVpn,
                          icon: const Icon(Icons.pause),
                          label: const Text('暂停 / 停止 VPN'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.redAccent,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // TUN Settings Section
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TUN Settings (网络网卡配置)', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _dnsController,
                            decoration: const InputDecoration(
                              labelText: 'TUN DNS IPv4',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Row(
                          children: [
                            const Text('IPv6:'),
                            Switch(
                              value: _enableIPv6,
                              onChanged: (val) => setState(() => _enableIPv6 = val),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Config File Editor
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('配置规则文件 (Xray JSON Rule)', style: theme.textTheme.titleSmall),
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.tune),
                          tooltip: '选择预设规则文件',
                          onSelected: (val) {
                            if (val == 'default') {
                              _configTextController.text = _formatJson(ConfigManager.defaultSampleRuleConfig);
                            } else if (val == 'direct') {
                              _configTextController.text = _formatJson(ConfigManager.directSampleRuleConfig);
                            }
                            _addLog('Loaded rule config preset: $val');
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'default',
                              child: Text('预设 1: 包含 Proxy 代理与路由规则'),
                            ),
                            PopupMenuItem(
                              value: 'direct',
                              child: Text('预设 2: 直连 Freedom 路由规则'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _configTextController,
                      maxLines: 10,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: '粘贴或编辑 Xray JSON 配置规则文件...',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        icon: const Icon(Icons.code),
                        label: const Text('格式化 JSON'),
                        onPressed: () {
                          setState(() {
                            _configTextController.text = _formatJson(_configTextController.text);
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Logs / Console Output
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('运行状态与日志', style: theme.textTheme.titleSmall),
                        TextButton(
                          onPressed: () => setState(() => _logs.clear()),
                          child: const Text('清空'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: 150,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: _logs.isEmpty
                          ? const Center(
                              child: Text('无日志信息', style: TextStyle(color: Colors.grey)),
                            )
                          : ListView.builder(
                              itemCount: _logs.length,
                              itemBuilder: (context, index) {
                                return Text(
                                  _logs[index],
                                  style: const TextStyle(
                                    color: Colors.greenAccent,
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Permission Check Action
            OutlinedButton.icon(
              onPressed: _checkPermission,
              icon: const Icon(Icons.security),
              label: const Text('检查 / 请求系统 VPN 权限'),
            ),
          ],
        ),
      ),
    );
  }
}
