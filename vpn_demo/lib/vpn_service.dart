import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:vpn_demo/config_manager.dart';
import 'package:vpn_demo/pigeon/messages.g.dart';
import 'package:vpn_demo/pigeon/model.dart';

class VpnServiceHandler implements BridgeFlutterApi {
  final void Function(VpnStatus status) onStatusChanged;
  final void Function(RefreshVpnResult result) onRefreshVpn;

  VpnServiceHandler({
    required this.onStatusChanged,
    required this.onRefreshVpn,
  });

  @override
  Future<void> vpnStatusChanged(VpnStatus status) async {
    onStatusChanged(status);
  }

  @override
  Future<void> refreshVpn(RefreshVpnResult result) async {
    onRefreshVpn(result);
  }
}

class DemoVpnService {
  static final DemoVpnService instance = DemoVpnService._();
  DemoVpnService._();

  final BridgeHostApi _hostApi = BridgeHostApi();
  final _statusController = StreamController<VpnStatus>.broadcast();

  VpnStatus _currentStatus = VpnStatus.disconnected;
  VpnStatus get currentStatus => _currentStatus;
  Stream<VpnStatus> get statusStream => _statusController.stream;

  bool _initialized = false;

  void init() {
    if (_initialized) return;
    _initialized = true;

    BridgeFlutterApi.setUp(
      VpnServiceHandler(
        onStatusChanged: (status) {
          _currentStatus = status;
          _statusController.add(status);
        },
        onRefreshVpn: (result) {
          debugPrint('VPN refreshed: $result');
        },
      ),
    );

    // Initial query
    queryStatus();
  }

  Future<NativeVpnCommandResult> queryStatus() async {
    try {
      final res = await _hostApi.readVpnStatus();
      return res;
    } catch (e) {
      debugPrint('Error reading VPN status: $e');
      return NativeVpnCommandResult(
        state: NativeVpnCommandState.failed,
        message: e.toString(),
      );
    }
  }

  Future<NativeVpnCommandResult> startVpn({
    required String xrayRuleJson,
    TunJson? tunSettings,
  }) async {
    try {
      // 1. Get files directory
      String filesDir;
      try {
        filesDir = await _hostApi.getTunFilesDir();
      } catch (_) {
        filesDir = '';
      }
      if (filesDir.isEmpty) {
        final docDir = await getApplicationSupportDirectory();
        filesDir = docDir.path;
      }

      // 2. Prepare start.json
      final request = ConfigManager.buildStartRequest(
        xrayRuleJson: xrayRuleJson,
        tunSettings: tunSettings,
      );
      await request.writeToStartFile(filesDir);

      // 3. Call startVpn
      _currentStatus = VpnStatus.connecting;
      _statusController.add(_currentStatus);

      final result = await _hostApi.startVpn();
      if (result.state == NativeVpnCommandState.failed) {
        _currentStatus = VpnStatus.disconnected;
        _statusController.add(_currentStatus);
      }
      return result;
    } catch (e) {
      _currentStatus = VpnStatus.disconnected;
      _statusController.add(_currentStatus);
      return NativeVpnCommandResult(
        state: NativeVpnCommandState.failed,
        message: e.toString(),
      );
    }
  }

  Future<NativeVpnCommandResult> stopVpn() async {
    try {
      _currentStatus = VpnStatus.disconnecting;
      _statusController.add(_currentStatus);

      final result = await _hostApi.stopVpn();
      return result;
    } catch (e) {
      return NativeVpnCommandResult(
        state: NativeVpnCommandState.failed,
        message: e.toString(),
      );
    }
  }

  Future<PlatformPermissionResult> queryPermission() async {
    try {
      return await _hostApi.queryPlatformPermission();
    } catch (e) {
      return PlatformPermissionResult(
        kind: PlatformPermissionKind.none,
        state: PlatformPermissionState.failed,
        message: e.toString(),
      );
    }
  }

  Future<PlatformPermissionResult> requestPermission() async {
    try {
      return await _hostApi.requestPlatformPermission();
    } catch (e) {
      return PlatformPermissionResult(
        kind: PlatformPermissionKind.none,
        state: PlatformPermissionState.failed,
        message: e.toString(),
      );
    }
  }
}
