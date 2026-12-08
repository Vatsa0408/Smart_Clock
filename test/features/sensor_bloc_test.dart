import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_clock/features/sensor/mibeacon.dart';
import 'package:smart_clock/features/sensor/sensor_bloc.dart';
import 'package:smart_clock/features/sensor/sensor_store.dart';
import 'package:smart_clock/features/sensor/view/sensor_history_panel.dart';
import 'package:smart_clock/shared/secrets.dart';

class _MockStorage extends Mock implements Storage {}

/// Nothing configured, like a fresh checkout without sensors.json.
class _EmptyStore extends SampleSensorStore {
  const _EmptyStore();
  @override
  Future<Map<String, SensorConfig>> loadConfig() async => {};
}

/// First scan ends at once (Bluetooth off); the second one works.
class _FlakyStore extends SampleSensorStore {
  _FlakyStore();
  int watches = 0;
  @override
  Stream<MiValues> watch(Map<String, Uint8List> keys) =>
      ++watches == 1 ? const Stream.empty() : super.watch(keys);
}

void main() {
  historyTests();
  setUp(() {
    final storage = _MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
  });

  test('storagePrefix is obfuscation-proof', () {
    expect(SensorBloc(const SampleSensorStore()).storagePrefix, 'SensorBloc');
  });

  blocTest<SensorBloc, SensorState>(
    'configured rooms receive readings',
    build: () => SensorBloc(const SampleSensorStore()),
    act: (b) => b.add(const SensorRequested()),
    wait: const Duration(milliseconds: 50),
    verify: (b) {
      expect(b.state.rooms.map((r) => r.name), ['Living Room', 'Bedroom', 'Bathroom']);
      expect(b.state.rooms.every((r) => r.temperature == 22.4 && r.seenAt != null), isTrue);
    },
  );

  blocTest<SensorBloc, SensorState>(
    'unconfigured rooms keep no reading',
    build: () => SensorBloc(const _EmptyStore()),
    act: (b) => b.add(const SensorRequested()),
    verify: (b) => expect(b.state.rooms.every((r) => r.temperature == null), isTrue),
  );

  test('scan that ends is restarted after the backoff', () async {
    final store = _FlakyStore();
    final b = SensorBloc(store, retryBase: const Duration(milliseconds: 10))..add(const SensorRequested());
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(store.watches, greaterThanOrEqualTo(2));
    expect(b.state.rooms.first.temperature, 22.4);
    await b.close();
  });

  group('BleSensorStore config in SecretsStore', () {
    late Directory dir;
    late BleSensorStore store;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('sensors');
      store = BleSensorStore(SecretsStore(dir));
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('unconfigured is empty, save/load round-trips, empty key keeps old, mac "" removes', () async {
      expect(await store.loadConfig(), isEmpty);
      await store.saveConfig('Bedroom', 'a4:c1:38:00:00:02', 'ab' * 16);
      expect((await store.loadConfig())['Bedroom'], (mac: 'A4:C1:38:00:00:02', key: 'ab' * 16));
      await store.saveConfig('Bedroom', 'A4:C1:38:00:00:09', '');
      expect((await store.loadConfig())['Bedroom'], (mac: 'A4:C1:38:00:00:09', key: 'ab' * 16));
      await store.saveConfig('Bedroom', '', '');
      expect(await store.loadConfig(), isEmpty);
    });
  });

  test('SensorConfigSaved saves, ignores invalid MAC, and restarts the scan', () async {
    final store = _RecordingStore();
    final b = SensorBloc(store)..add(const SensorRequested());
    await Future<void>.delayed(const Duration(milliseconds: 20));
    b.add(const SensorConfigSaved('Bedroom', 'nope', ''));
    b.add(SensorConfigSaved('Bedroom', 'A4:C1:38:00:00:02', 'ab' * 16));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(store.saved, ['Bedroom']);
    expect(store.cancels, greaterThanOrEqualTo(1)); // first scan was cancelled by the restart
    await b.close();
  });
}

final _t0 = DateTime.utc(2026, 1, 1, 12, 3);

void historyTests() {
  test('lowRooms: below 15 % only, configured only', () {
    RoomSensor r(String n, int? b) => RoomSensor(n, mac: 'M', key: 'K', battery: b);
    final st = SensorState(rooms: [r('A', 14), r('B', 15), r('C', null), const RoomSensor('D', battery: 1)]);
    expect(st.lowRooms, {'A'});
  });

  group('history', () {
    test('one sample per 10 min bucket (latest wins), nulls ignored, 24 h window', () {
      var h = addSample(const [], 20, 50, _t0);
      h = addSample(h, 21, 51, _t0.add(const Duration(minutes: 5)));
      expect(h.map((s) => s.t), [21.0]);
      expect(addSample(h, null, 50, _t0), h);
      h = addSample(h, 22, 52, _t0.add(const Duration(hours: 25)));
      expect(h.map((s) => s.t), [22.0]);
      var many = <Sample>[];
      for (var i = 0; i < 150; i++) {
        many = addSample(many, 20, 50, _t0.add(Duration(minutes: 10 * i)));
      }
      expect(many.length, 144);
    });

    test('json keeps one decimal; painter repaints only on change', () {
      final r = RoomSensor('Bedroom', history: [(at: 100, t: 21.46, h: 48.4)]);
      final back = RoomSensor.fromJson(r.toJson());
      expect(back.history.single, (at: 100, t: 21.5, h: 48.0));
      final a = Sparkline(const [1, 2], const Color(0xFF000000));
      expect(a.shouldRepaint(Sparkline(const [1, 3], const Color(0xFF000000))), isTrue);
    });
  });
}

class _RecordingStore extends SampleSensorStore {
  _RecordingStore();
  final saved = <String>[];
  int cancels = 0;
  @override
  Future<void> saveConfig(String room, String mac, String key) async => saved.add(room);
  @override
  Stream<MiValues> watch(Map<String, Uint8List> keys) {
    final c = StreamController<MiValues>(onCancel: () => cancels++);
    return c.stream;
  }
}
