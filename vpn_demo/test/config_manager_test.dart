import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:vpn_demo/config_manager.dart';
import 'package:vpn_demo/pigeon/model.dart';

void main() {
  test('ConfigManager generates valid default JSON rule config', () {
    final defaultConfig = ConfigManager.defaultSampleRuleConfig;
    expect(defaultConfig, isNotEmpty);

    final jsonMap = jsonDecode(defaultConfig) as Map<String, dynamic>;
    expect(jsonMap.containsKey('inbounds'), isTrue);
    expect(jsonMap.containsKey('outbounds'), isTrue);
    expect(jsonMap.containsKey('routing'), isTrue);
  });

  test('ConfigManager generates valid direct JSON rule config', () {
    final directConfig = ConfigManager.directSampleRuleConfig;
    expect(directConfig, isNotEmpty);

    final jsonMap = jsonDecode(directConfig) as Map<String, dynamic>;
    expect(jsonMap.containsKey('inbounds'), isTrue);
    expect(jsonMap.containsKey('outbounds'), isTrue);
  });

  test('ConfigManager buildStartRequest formats StartVpnRequest properly', () {
    final ruleJson = ConfigManager.defaultSampleRuleConfig;
    final tunSettings = TunJson(tunDnsIPv4: '8.8.8.8', enableIPv6: true);

    final request = ConfigManager.buildStartRequest(
      xrayRuleJson: ruleJson,
      tunSettings: tunSettings,
    );

    expect(request.tun?.tunDnsIPv4, equals('8.8.8.8'));
    expect(request.tun?.enableIPv6, isTrue);
    expect(request.coreInvokeText, contains('runXray'));

    final invokeMap = jsonDecode(request.coreInvokeText!) as Map<String, dynamic>;
    expect(invokeMap['method'], equals('runXray'));
    expect(invokeMap['payload'], isNotNull);
  });
}
