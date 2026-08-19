import 'dart:convert';
import 'dart:io';

class TunJson {
  String? tunDnsIPv4;
  String? tunDnsIPv6;
  bool? enableIPv6;
  bool? enableDot;
  String? dnsServerName;
  bool? includeAllNetworks;
  bool? excludeLocalNetworks;
  bool? excludeCellularServices;
  bool? excludeAPNs;
  bool? excludeDeviceCommunication;
  bool? onDemandEnabled;

  TunJson({
    this.tunDnsIPv4 = "1.1.1.1",
    this.tunDnsIPv6 = "2606:4700:4700::1111",
    this.enableIPv6 = false,
    this.enableDot = false,
    this.dnsServerName,
    this.includeAllNetworks = false,
    this.excludeLocalNetworks = true,
    this.excludeCellularServices = true,
    this.excludeAPNs = true,
    this.excludeDeviceCommunication = true,
    this.onDemandEnabled = false,
  });

  Map<String, dynamic> toJson() => {
        'tunDnsIPv4': tunDnsIPv4,
        'tunDnsIPv6': tunDnsIPv6,
        'enableIPv6': enableIPv6,
        'enableDot': enableDot,
        'dnsServerName': dnsServerName,
        'includeAllNetworks': includeAllNetworks,
        'excludeLocalNetworks': excludeLocalNetworks,
        'excludeCellularServices': excludeCellularServices,
        'excludeAPNs': excludeAPNs,
        'excludeDeviceCommunication': excludeDeviceCommunication,
        'onDemandEnabled': onDemandEnabled,
      };

  factory TunJson.fromJson(Map<String, dynamic> json) => TunJson(
        tunDnsIPv4: json['tunDnsIPv4'] as String?,
        tunDnsIPv6: json['tunDnsIPv6'] as String?,
        enableIPv6: json['enableIPv6'] as bool?,
        enableDot: json['enableDot'] as bool?,
        dnsServerName: json['dnsServerName'] as String?,
        includeAllNetworks: json['includeAllNetworks'] as bool?,
        excludeLocalNetworks: json['excludeLocalNetworks'] as bool?,
        excludeCellularServices: json['excludeCellularServices'] as bool?,
        excludeAPNs: json['excludeAPNs'] as bool?,
        excludeDeviceCommunication: json['excludeDeviceCommunication'] as bool?,
        onDemandEnabled: json['onDemandEnabled'] as bool?,
      );
}

class StartVpnRequest {
  TunJson? tun;
  int? pingPort;
  String? pingAuth;
  int? metricsPort;
  String? coreInvokeText;

  StartVpnRequest({
    this.tun,
    this.pingPort = 0,
    this.pingAuth = '',
    this.metricsPort = 0,
    this.coreInvokeText,
  });

  Map<String, dynamic> toJson() => {
        'tun': tun?.toJson(),
        'pingPort': pingPort,
        'pingAuth': pingAuth,
        'metricsPort': metricsPort,
        'coreInvokeText': coreInvokeText,
      };

  factory StartVpnRequest.fromJson(Map<String, dynamic> json) => StartVpnRequest(
        tun: json['tun'] != null ? TunJson.fromJson(json['tun'] as Map<String, dynamic>) : null,
        pingPort: json['pingPort'] as int?,
        pingAuth: json['pingAuth'] as String?,
        metricsPort: json['metricsPort'] as int?,
        coreInvokeText: json['coreInvokeText'] as String?,
      );

  Future<void> writeToStartFile(String filesDir) async {
    final runDir = Directory('$filesDir/run');
    if (!await runDir.exists()) {
      await runDir.create(recursive: true);
    }
    final file = File('${runDir.path}/start.json');
    const encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString(encoder.convert(toJson()));
  }
}

class LibXrayInvokeRequest {
  String? method;
  Map<String, dynamic>? payload;

  LibXrayInvokeRequest({this.method = 'runXray', this.payload});

  Map<String, dynamic> toJson() => {
        'apiVersion': 2,
        'method': method,
        if (payload != null) 'payload': payload,
      };
}

class RunXrayRequest {
  String? xrayJson;

  RunXrayRequest(this.xrayJson);

  Map<String, dynamic> toJson() => {
        'xrayJson': xrayJson,
      };
}
