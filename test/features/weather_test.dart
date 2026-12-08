import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_clock/features/weather/weather_bloc.dart';
import 'package:smart_clock/features/weather/weather_store.dart';

class _MockStore extends Mock implements WeatherStore {}

class _MockStorage extends Mock implements Storage {}

void main() {
  test('parseOpenMeteo reads a real response', () {
    final j = jsonDecode(File('test/fixtures/open_meteo.json').readAsStringSync()) as Map<String, dynamic>;
    expect(parseOpenMeteo(j), const Weather(11, 'Rain', 11, 8));
  });

  test('storagePrefix is obfuscation-proof', () async {
    final storage = _MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    HydratedBloc.storage = storage;
    final b = WeatherBloc(const SampleWeatherStore());
    expect(b.storagePrefix, 'WeatherBloc');
    await b.close();
  });

  test('a failed refresh retries on its own and recovers', () async {
    final storage = _MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
    final store = _FlakyStore(failures: 2);
    final b = WeatherBloc(store, retryBase: const Duration(milliseconds: 10))
      ..add(const WeatherLocationsSet(47.7, 10.3, 12.9, 77.5));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(store.calls, 4); // home + world per attempt; the 2 failures hit the first attempt
    expect(b.state.world, isNotNull);
    expect(b.state.local, isNotNull);
    expect(b.state.error, isFalse);
    await b.close();
  });

  test('parseOpenMeteo reads hourly and 15-minute data', () {
    final j = jsonDecode(File('test/fixtures/open_meteo_detail.json').readAsStringSync()) as Map<String, dynamic>;
    final w = parseOpenMeteo(j);
    expect(w.hourly.length, 3);
    expect(w.hourly.first, (at: 1762761600, temp: 11, code: 61, pop: 80));
    expect(w.rain15[2], (1762763400, 0.4));
    expect(w.daily.length, 2);
    expect(w.daily[0], (at: 1762732800, high: 11, low: 8, code: 61, pop: 80)); // shifted by utc_offset 3600
    expect(w.daily[1].pop, 0); // null probability
    expect(Weather.fromJson(w.toJson()), w);
  });

  test('old cached JSON without daily still parses', () {
    expect(Weather.fromJson(const {'t': 1, 'c': 'Clear', 'h': 2, 'l': 0}).daily, isEmpty);
  });

  test('rainHint', () {
    const t0 = 1762761600;
    DateTime at(int s) => DateTime.fromMillisecondsSinceEpoch(s * 1000);
    final slots = [for (final (i, mm) in [0.0, 0.0, 0.4, 0.0].indexed) (t0 + i * 900, mm)];
    expect(rainHint(slots, at(t0)), 'Rain in 30 min');
    expect(rainHint(slots, at(t0 + 1850)), 'Raining now');
    expect(rainHint(slots, at(t0 + 2700)), isNull); // wet slot is over
    expect(rainHint([for (final (a, _) in slots) (a, 0.0)], at(t0)), isNull);
  });

  group('locations', () {
    late _MockStore store;
    setUp(() {
      final storage = _MockStorage();
      when(() => storage.read(any())).thenReturn(null);
      when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
      HydratedBloc.storage = storage;
      store = _MockStore();
      when(() => store.fetch(any(), any(), detail: any(named: 'detail')))
          .thenAnswer((_) async => const Weather(1, 'Clear', 2, 0));
    });

    test('a new place resets, then fetches with the new coordinates; the same place is ignored', () async {
      final b = WeatherBloc(store)..add(const WeatherLocationsSet(48.1, 11.6, 12.9, 77.5));
      await pumpEventQueue();
      verify(() => store.fetch(48.1, 11.6, detail: true)).called(1);
      verify(() => store.fetch(12.9, 77.5, detail: true)).called(1);
      expect(b.state.loc, [48.1, 11.6, 12.9, 77.5]);
      expect(b.state.local, isNotNull);
      clearInteractions(store);
      b.add(const WeatherLocationsSet(48.1, 11.6, 12.9, 77.5));
      await pumpEventQueue();
      verifyNever(() => store.fetch(any(), any(), detail: any(named: 'detail')));
      await b.close();
    });

    test('without locations nothing is fetched', () async {
      final b = WeatherBloc(store)..add(const WeatherRequested());
      await pumpEventQueue();
      verifyNever(() => store.fetch(any(), any(), detail: any(named: 'detail')));
      await b.close();
    });
  });
}

class _FlakyStore extends SampleWeatherStore {
  _FlakyStore({required this.failures});
  int failures;
  int calls = 0;
  @override
  Future<Weather> fetch(double lat, double lon, {bool detail = false}) async {
    calls++;
    if (failures-- > 0) throw const SocketException('offline');
    return super.fetch(lat, lon, detail: detail);
  }
}
