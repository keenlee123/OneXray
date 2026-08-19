import 'dart:convert';
import 'package:vpn_demo/pigeon/model.dart';

class ConfigManager {
  /// Default sample Xray configuration rule (JSON string)
  static String get defaultSampleRuleConfig => jsonEncode({
        "log": {"loglevel": "warning"},
        "inbounds": [
          {
            "tag": "tunIn",
            "port": 10808,
            "protocol": "socks",
            "settings": {"auth": "noauth", "udp": true}
          }
        ],
        "outbounds": [
          {
            "tag": "proxy",
            "protocol": "socks",
            "settings": {
              "servers": [
                {
                  "address": "127.0.0.1",
                  "port": 1080
                }
              ]
            }
          },
          {
            "tag": "direct",
            "protocol": "freedom"
          },
          {
            "tag": "block",
            "protocol": "blackhole"
          }
        ],
        "routing": {
          "domainStrategy": "AsIs",
          "rules": [
            {
              "type": "field",
              "outboundTag": "direct",
              "ip": ["geojson:private"]
            }
          ]
        }
      });

  /// Sample direct route configuration
  static String get directSampleRuleConfig => jsonEncode({
        "log": {"loglevel": "warning"},
        "inbounds": [
          {
            "tag": "tunIn",
            "port": 10808,
            "protocol": "socks",
            "settings": {"auth": "noauth", "udp": true}
          }
        ],
        "outbounds": [
          {
            "tag": "direct",
            "protocol": "freedom"
          }
        ]
      });

  /// Format start request with given xrayJson rule and tunSettings
  static StartVpnRequest buildStartRequest({
    required String xrayRuleJson,
    TunJson? tunSettings,
  }) {
    final tun = tunSettings ?? TunJson();

    final invokeReq = LibXrayInvokeRequest(
      method: 'runXray',
      payload: RunXrayRequest(xrayRuleJson).toJson(),
    );

    final coreInvokeText = jsonEncode(invokeReq.toJson());

    return StartVpnRequest(
      tun: tun,
      pingPort: 0,
      pingAuth: '',
      metricsPort: 0,
      coreInvokeText: coreInvokeText,
    );
  }
}
