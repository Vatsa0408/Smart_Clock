import 'dart:convert';

import 'package:equatable/equatable.dart';

import '../../shared/secrets.dart';
import 'tuya_protocol.dart';

final class Plug extends Equatable {
  const Plug(this.id, this.name, {this.on = false, this.online = true, this.watts});
  final String id, name;
  final bool on, online;
  final double? watts; // null = plug has no metering DP

  Plug copyWith({bool? on, bool? online}) =>
      Plug(id, name, on: on ?? this.on, online: online ?? this.online, watts: watts);

  @override
  List<Object?> get props => [id, name, on, online, watts];
}

typedef PlugConfig = ({String id, String name, String key, String? ip, String version});

/// Accepts tinytuya's devices.json (list of {name,id,key,ver,ip}) or our own stored list. Pure; tested.
/// Throws FormatException with a user-readable message that never contains a key.
List<PlugConfig> parsePlugConfigs(Object? raw) {
  final list = raw is String ? jsonDecode(raw) : raw;
  if (list is! List || list.isEmpty) throw const FormatException('Expected a JSON list of devices');
  return [
    for (final m in list.whereType<Map>())
      if (m['id'] is String && m['key'] is String && (m['key'] as String).length == 16)
        (
          id: m['id'] as String,
          name: '${m['name'] ?? 'Plug'}'.trim(),
          key: m['key'] as String,
          ip: (m['ip'] as String?)?.isEmpty ?? true ? null : m['ip'] as String,
          version: '${m['version'] ?? m['ver'] ?? '3.3'}',
        )
      else
        throw FormatException('Device without id or 16-character key: ${m['name'] ?? '?'}'),
  ];
}

Map<String, Object?> configToJson(PlugConfig c) =>
    {'id': c.id, 'name': c.name, 'key': c.key, 'ip': c.ip, 'version': c.version};

/// DP 1 = switch; DP 19 = power in 0.1 W (assumed).
/// ponytail: fixed scale, unverified on the HBN plug; compare with the Smart Life reading and adjust.
({bool on, double? watts}) parseDps(Map dps) => (
      on: dps['1'] == true,
      watts: dps['19'] is num ? (dps['19'] as num) / 10 : null,
    );

/// Tuya local LAN (TCP 6668), protocol 3.3 only. One short connection per call: many plugs accept a single client.
class TuyaPlugStore {
  const TuyaPlugStore(this._secrets);
  final SecretsStore _secrets;
  static const _key = 'tuya_plugs';

  Future<List<PlugConfig>> configs() async {
    final raw = await _secrets.get<List<dynamic>>(_key);
    return raw == null ? const [] : parsePlugConfigs(raw);
  }

  Future<void> saveConfigs(List<PlugConfig> c) =>
      _secrets.set(_key, c.isEmpty ? null : [for (final x in c) configToJson(x)]);

  Future<({bool on, double? watts})> status(PlugConfig c) async {
    final r = await tuyaStatus(_ip(c), c.id, c.key);
    return parseDps(r?['dps'] as Map? ?? (throw const FormatException('No dps in reply')));
  }

  Future<void> setOn(PlugConfig c, bool on) => tuyaSetSwitch(_ip(c), c.id, c.key, on);

  /// UDP 6666/6667 beacons -> {id: (ip, version)}.
  Future<Map<String, ({String ip, String version})>> scan() => tuyaScan();

  String _ip(PlugConfig c) {
    if (c.version != '3.3') throw UnsupportedError('Tuya protocol ${c.version} is not supported (3.3 only)');
    return c.ip ?? (throw StateError('no IP'));
  }
}
