import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import '../../shared/secrets.dart';
import 'package:universal_ble/universal_ble.dart';

import 'mibeacon.dart';

const roomNames = ['Living Room', 'Bedroom', 'Bathroom'];

/// Magnus formula (b = 17.62, c = 243.12 C), valid about -45..60 C.
double dewPoint(double tC, double rh) {
  final g = math.log(rh.clamp(1, 100) / 100) + 17.62 * tC / (243.12 + tC);
  return 243.12 * g / (17.62 - g);
}

bool needsVentilation(double rh) => rh > 60; // ponytail: plain RH rule; outdoor dew point is the upgrade

const sensorLowPct = 15; // ponytail: fixed; move to Settings if a sensor model reports differently

typedef SensorConfig = ({String mac, String key});

/// [at] = epoch minutes, rounded down to 10.
typedef Sample = ({int at, double t, double h});

/// Keeps the newest value of each 10 min bucket and drops anything older than 24 h (max 144).
/// ponytail: lives in the hydrated SensorBloc JSON (about 6 KB); move to its own file if advert rate makes writes heavy.
List<Sample> addSample(List<Sample> hist, double? t, double? h, DateTime now) {
  if (t == null || h == null) return hist;
  final at = now.millisecondsSinceEpoch ~/ 60000 ~/ 10 * 10;
  return [
    for (final s in hist)
      if (s.at > at - 24 * 60 && s.at != at) s,
    (at: at, t: t, h: h),
  ];
}

final class RoomSensor extends Equatable {
  const RoomSensor(this.name,
      {this.mac = '',
      this.key = '',
      this.temperature,
      this.humidity,
      this.battery,
      this.seenAt,
      this.history = const []});

  final String name;
  final String mac; // 'A4:C1:38:..' upper-case, empty if not configured
  final String key; // 32 hex chars; never persisted
  final double? temperature;
  final double? humidity;
  final int? battery;
  final DateTime? seenAt;
  final List<Sample> history;

  bool get configured => mac.isNotEmpty && key.isNotEmpty;

  bool get lowBattery => configured && battery != null && battery! < sensorLowPct;

  RoomSensor withConfig(SensorConfig? c) => RoomSensor(name,
      mac: c?.mac ?? '',
      key: c?.key ?? '',
      temperature: temperature,
      humidity: humidity,
      battery: battery,
      seenAt: seenAt,
      history: history);

  RoomSensor merge(MiValues v) {
    final now = DateTime.now(), t = v.temperature ?? temperature, h = v.humidity ?? humidity;
    return RoomSensor(name,
        mac: mac,
        key: key,
        temperature: t,
        humidity: h,
        battery: v.battery ?? battery,
        seenAt: now,
        history: addSample(history, t, h, now));
  }

  /// Persists readings only; the bindkey stays in the local config file.
  Map<String, Object?> toJson() =>
      {'name': name, 't': temperature, 'h': humidity, 'b': battery, 'seen': seenAt?.toIso8601String(),
        'hist': [for (final s in history) [s.at, (s.t * 10).round(), s.h.round()]],
      };

  factory RoomSensor.fromJson(Map<String, dynamic> j) => RoomSensor(j['name'] as String,
      temperature: (j['t'] as num?)?.toDouble(),
      humidity: (j['h'] as num?)?.toDouble(),
      battery: (j['b'] as num?)?.toInt(),
      seenAt: DateTime.tryParse(j['seen'] as String? ?? ''),
      history: [
        for (final e in j['hist'] as List? ?? const [])
          (at: e[0] as int, t: (e[1] as int) / 10, h: (e[2] as int).toDouble()),
      ]);

  @override
  List<Object?> get props => [name, mac, key, temperature, humidity, battery, seenAt, history];
}

/// Source of room sensor readings. Swap in e.g. a Home Assistant store later.
abstract interface class SensorStore {
  /// Room name -> MAC and bindkey. Empty when nothing is configured.
  Future<Map<String, SensorConfig>> loadConfig();

  /// Stores one room's MAC and bindkey; [mac] '' removes the room, [key] '' keeps the stored key.
  Future<void> saveConfig(String room, String mac, String key);

  /// Emits decoded values for the given MAC -> bindkey map until cancelled.
  Stream<MiValues> watch(Map<String, Uint8List> keys);
}

final _macRe = RegExp(r'^([0-9A-F]{2}:){5}[0-9A-F]{2}$');
final _keyRe = RegExp(r'^[0-9a-fA-F]{32}$');

bool isMac(String s) => _macRe.hasMatch(s.toUpperCase());
bool isBindkey(String s) => _keyRe.hasMatch(s);

/// Room -> MAC and bindkey; entries that are malformed are dropped.
Map<String, SensorConfig> parseSensorConfig(Map<String, dynamic> j) => {
      for (final MapEntry(key: room, value: c) in j.entries)
        if (c is Map && isMac('${c['mac']}') && isBindkey('${c['key']}'))
          room: (mac: '${c['mac']}'.toUpperCase(), key: '${c['key']}'),
    };

/// Passive BLE scan of Xiaomi MiBeacon advertisements, decrypted with bindkeys
/// from the app-private [SecretsStore] (entered in Settings), never bundled in the APK.
class BleSensorStore implements SensorStore {
  const BleSensorStore(this._secrets);
  final SecretsStore _secrets;

  @override
  Future<Map<String, SensorConfig>> loadConfig() async =>
      parseSensorConfig(await _secrets.get<Map<String, dynamic>>('sensors') ?? {}); // none -> cards show "--"

  @override
  Future<void> saveConfig(String room, String mac, String key) async {
    final m = {...?await _secrets.get<Map<String, dynamic>>('sensors')};
    if (mac.isEmpty) {
      m.remove(room);
    } else {
      final keep = (m[room] as Map?)?['key'];
      m[room] = {'mac': mac.toUpperCase(), 'key': key.isEmpty ? keep : key};
    }
    await _secrets.set('sensors', m);
  }

  @override
  Stream<MiValues> watch(Map<String, Uint8List> keys) {
    final c = StreamController<MiValues>();
    Timer? restart;
    c.onListen = () async {
      try {
        await UniversalBle.requestPermissions();
        UniversalBle.onScanResult = (dev) {
          for (final MapEntry(:key, :value) in dev.serviceData.entries) {
            if (!key.toLowerCase().contains('fe95')) continue;
            final v = parseMiBeacon(value, keys);
            if (v != null && keys.containsKey(v.mac)) c.add(v);
          }
        };
        // One long scan, no start/stop cycling (Android throttles >5 starts per 30 s).
        await UniversalBle.startScan();
        // Android downgrades scans >30 min to opportunistic: restart every 25 min.
        restart = Timer.periodic(const Duration(minutes: 25), (_) async {
          try {
            await UniversalBle.stopScan();
            await UniversalBle.startScan();
          } catch (e) {
            c.addError(e);
            await c.close(); // ends the stream so SensorBloc retries
          }
        });
      } catch (e) {
        c.addError(e);
        await c.close(); // ends the stream so SensorBloc retries
      }
    };
    c.onCancel = () async {
      restart?.cancel();
      UniversalBle.onScanResult = null;
      try {
        await UniversalBle.stopScan();
      } catch (_) {}
    };
    return c.stream;
  }
}

/// For tests and machines without Bluetooth.
class SampleSensorStore implements SensorStore {
  const SampleSensorStore();

  @override
  Future<void> saveConfig(String room, String mac, String key) async {}

  @override
  Future<Map<String, SensorConfig>> loadConfig() async => {
        for (final (i, n) in roomNames.indexed)
          n: (mac: 'A4:C1:38:00:00:0$i', key: '00' * 16),
      };

  @override
  Stream<MiValues> watch(Map<String, Uint8List> keys) => Stream.fromIterable([
        for (final mac in keys.keys) (mac: mac, temperature: 22.4, humidity: 48.0, battery: 85),
      ]);
}
