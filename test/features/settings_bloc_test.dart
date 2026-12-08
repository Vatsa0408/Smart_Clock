import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:smart_clock/features/settings/settings_bloc.dart';
import 'package:smart_clock/features/sensor/sensor_store.dart';
import 'package:smart_clock/features/settings/settings_store.dart';
import 'package:smart_clock/shared/ui.dart';

class _MockStorage extends Mock implements Storage {}

void main() {
  setUpAll(tzdata.initializeTimeZones);
  late SettingsBloc bloc;

  setUp(() {
    final storage = _MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
    bloc = SettingsBloc(const SettingsStore());
  });
  tearDown(() => bloc.close());

  test('defaults and storagePrefix', () {
    expect(bloc.state, const SettingsState());
    expect(bloc.state.nightStartMin, 1320);
    expect(bloc.state.nightEndMin, 420);
    expect(bloc.storagePrefix, 'SettingsBloc');
    expect(bloc.state.burnInOrbit, isTrue);
  });

  test('events clamp, and a partial schedule keeps the rest', () async {
    bloc.add(const SettingsNightScheduleChanged(brightness: 0.9));
    bloc.add(const SettingsLowBatteryChanged(2));
    bloc.add(const SettingsOverheatChanged(99));
    bloc.add(const SettingsNightScheduleChanged(startMin: 1380));
    await pumpEventQueue();
    expect(bloc.state.nightBrightness, 0.5);
    expect(bloc.state.lowBatteryPct, 5);
    expect(bloc.state.overheatC, 55);
    expect(bloc.state.nightStartMin, 1380);
    expect(bloc.state.nightEndMin, 420);
  });

  test('json round-trips, empty json gives defaults, keys are an allow-list (no secrets)', () {
    const s = SettingsState(
      nightStartMin: 1,
      nightEndMin: 2,
      nightBrightness: 0.3,
      lowBatteryPct: 33,
      overheatC: 50,
      burnInOrbit: false,
      nightAuto: false,
      ambient: false,
      keepProtect: false,
      homeLat: 48.1,
      homeLon: 11.6,
      homeLabel: 'Munich · Germany',
      worldLat: 1,
      worldLon: 2,
      worldLabel: 'X',
      worldZone: 'Europe/Berlin',
    );
    expect(SettingsState.fromJson(s.toJson()), s);
    expect(SettingsState.fromJson({}), const SettingsState());
    expect(const SettingsState().toJson().keys.toSet(), {
      'ns',
      'ne',
      'nb',
      'lb',
      'oh',
      'bo',
      'na',
      'am',
      'cp',
      'hl',
      'hn',
      'hc',
      'wl',
      'wn',
      'wc',
      'wz',
      'co',
      'f',
    });
  });

  test('defaults equal the previous hard-coded places', () {
    const d = SettingsState();
    expect((d.homeLat, d.homeLabel), (47.7267, 'Kempten · Germany'));
    expect((d.worldLabel, d.worldZone), ('Bangalore · India', 'Asia/Kolkata'));
  });

  test('home place is set; world place needs a known zone', () async {
    bloc.add(const SettingsHomePlaceSet((lat: 48.1, lon: 11.6, label: 'Munich · Germany', zone: null)));
    bloc.add(const SettingsWorldPlaceSet((lat: 1, lon: 2, label: 'A', zone: null)));
    bloc.add(const SettingsWorldPlaceSet((lat: 1, lon: 2, label: 'B', zone: 'Mars/Base')));
    await pumpEventQueue();
    expect(bloc.state.homeLabel, 'Munich · Germany');
    expect(bloc.state.worldLabel, 'Bangalore · India');
    bloc.add(const SettingsWorldPlaceSet((lat: 40.7, lon: -74, label: 'New York · US', zone: 'America/New_York')));
    await pumpEventQueue();
    expect((bloc.state.worldLabel, bloc.state.worldZone), ('New York · US', 'America/New_York'));
  });

  test('parsePlaces reads geocoding results and tolerates none', () {
    final j = jsonDecode(File('test/fixtures/geocoding.json').readAsStringSync()) as Map<String, dynamic>;
    final p = parsePlaces(j);
    expect(p.first, (lat: 47.72674, lon: 10.31389, label: 'Kempten · Germany', zone: 'Europe/Berlin'));
    expect(p.last.label, 'Nowhere · Region');
    expect(p.last.zone, isNull);
    expect(parsePlaces({}), isEmpty);
  });

  test('sensor offsets clamp and round, round-trip; fahrenheit toggles', () async {
    bloc.add(const SettingsSensorOffsetSet('Bathroom', 9, -99));
    bloc.add(const SettingsSensorOffsetSet('Bedroom', -0.44, 2.4));
    bloc.add(const SettingsFahrenheitToggled(true));
    await pumpEventQueue();
    expect(bloc.state.offsetFor('Bathroom'), (3.0, -10.0));
    expect(bloc.state.offsetFor('Bedroom'), (-0.4, 2.0));
    expect(bloc.state.offsetFor('Living Room'), (0.0, 0.0));
    expect(bloc.state.fahrenheit, isTrue);
    expect(SettingsState.fromJson(bloc.state.toJson()), bloc.state);
  });

  test('dew point, ventilation and fmtTemp', () {
    expect(dewPoint(20, 50), closeTo(9.3, .1));
    expect(dewPoint(25, 100), closeTo(25, .1));
    expect(needsVentilation(61) && !needsVentilation(60), isTrue);
    expect(fmtTemp(20, true), '68.0°F');
    expect(fmtTemp(14, false, digits: 0, unit: false), '14°');
  });
}
