// Goldens are rendered by the host's text stack: generated on Windows here, so CI (Linux) excludes
// the tag (`flutter test --exclude-tags golden`). Regenerate: flutter test --tags golden --update-goldens
@Tags(['golden'])
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_clock/features/alarms/alarms_bloc.dart';
import 'package:smart_clock/features/calendar/calendar_bloc.dart';
import 'package:smart_clock/features/calendar/calendar_store.dart';
import 'package:smart_clock/features/clock/clock_bloc.dart';
import 'package:smart_clock/features/clock/clock_store.dart';
import 'package:smart_clock/features/charge_control/charge_control_bloc.dart';
import 'package:smart_clock/features/charge_control/charge_control_store.dart';
import 'package:smart_clock/features/device_battery/device_battery_bloc.dart';
import 'package:smart_clock/features/device_battery/device_battery_store.dart';
import 'package:smart_clock/features/diagnostics/diagnostics_bloc.dart';
import 'package:smart_clock/features/diagnostics/diagnostics_store.dart';
import 'package:smart_clock/features/display/display_bloc.dart';
import 'package:smart_clock/features/display/display_store.dart';
import 'package:smart_clock/features/dock/dock_bloc.dart';
import 'package:smart_clock/features/dock/dock_store.dart';
import 'package:smart_clock/features/messages/messages_bloc.dart';
import 'package:smart_clock/features/messages/messages_store.dart';
import 'package:smart_clock/features/now_playing/now_playing_bloc.dart';
import 'package:smart_clock/features/now_playing/now_playing_store.dart';
import 'package:smart_clock/features/panel/panel_bloc.dart';
import 'package:smart_clock/features/sensor/sensor_bloc.dart';
import 'package:smart_clock/features/sensor/sensor_store.dart';
import 'package:smart_clock/features/settings/settings_bloc.dart';
import 'package:smart_clock/features/settings/settings_store.dart';
import 'package:smart_clock/features/speaker/speaker_bloc.dart';
import 'package:smart_clock/features/cast_devices/cast_devices_bloc.dart';
import 'package:smart_clock/features/cast_devices/cast_devices_store.dart';
import 'package:smart_clock/features/smart_plug/smart_plug_bloc.dart';
import 'package:smart_clock/features/speaker/speaker_store.dart';
import 'package:smart_clock/features/timers/timers_bloc.dart';
import 'package:smart_clock/features/todo/todo_bloc.dart';
import 'package:smart_clock/features/weather/weather_bloc.dart';
import 'package:smart_clock/features/weather/weather_store.dart';
import 'package:smart_clock/main.dart';
import 'package:smart_clock/shared/secrets.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;

class _MockStorage extends Mock implements Storage {}

class _MockSpeakerStore extends Mock implements SpeakerStore {}

class _FixedClock extends ClockStore {
  const _FixedClock();
  @override
  DateTime now() => DateTime(2026, 11, 18, 9, 41, 7);
  @override
  Stream<DateTime> ticks() => const Stream.empty();
}

Future<ByteData> _font(String path) async => ByteData.sublistView(File(path).readAsBytesSync());

void main() {
  setUpAll(() async {
    tzdata.initializeTimeZones();
    await (FontLoader('RobotoFlex')..addFont(_font('assets/fonts/RobotoFlex.ttf'))).load();
  });

  for (final page in [0, 1, 2]) {
    testWidgets('wall page $page', (tester) async {
      final storage = _MockStorage();
      when(() => storage.read(any())).thenReturn(null);
      when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
      HydratedBloc.storage = storage;
      final speaker = _MockSpeakerStore();
      when(() => speaker.status).thenAnswer((_) => const Stream.empty());
      when(speaker.discover).thenAnswer((_) async => null);
      when(speaker.disconnect).thenAnswer((_) async {});
      final secrets = SecretsStore(Directory.systemTemp.createTempSync());
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => SettingsBloc(const SettingsStore())),
          BlocProvider(create: (_) => DiagnosticsBloc(DiagnosticsStore(Directory.systemTemp))),
          BlocProvider(create: (_) => ClockBloc(store: const _FixedClock())),
          BlocProvider(create: (_) => WeatherBloc(const SampleWeatherStore())..add(const WeatherLocationsSet(47.7, 10.3, 12.9, 77.5))),
          BlocProvider(create: (_) => SensorBloc(const SampleSensorStore())),
          BlocProvider(create: (_) => SpeakerBloc(speaker)),
          BlocProvider(create: (_) => CastDevicesBloc(_NoCast())),
          BlocProvider(create: (_) => SmartPlugBloc(_NoPlugs(), poll: const Duration(hours: 1))),
          BlocProvider(create: (_) => DockBloc(const DockStore())),
          BlocProvider(create: (_) => AlarmsBloc()),
          BlocProvider(create: (_) => TimersBloc()),
          BlocProvider(create: (_) => TodoBloc()),
          BlocProvider(create: (_) => CalendarBloc(CalendarStore(secrets))),
          BlocProvider(create: (_) => MessagesBloc(MessagesStore(secrets))),
          BlocProvider(create: (_) => PanelBloc()),
          BlocProvider(create: (_) => NowPlayingBloc(const NowPlayingStore())),
          BlocProvider(create: (_) => DisplayBloc(const DisplayStore())),
          BlocProvider(create: (_) => DeviceBatteryBloc(DeviceBatteryStore())),
          BlocProvider(create: (_) => ChargeControlBloc(const ChargeControlStore())),
        ],
        // disableAnimations freezes the Loop animations (same path as night dim).
        child: MaterialApp(
          home: Builder(
            builder: (c) => MediaQuery(
              data: MediaQuery.of(c).copyWith(disableAnimations: true),
              child: const WallDisplay(),
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(seconds: 3));
      for (var i = 0; i < page; i++) {
        await tester.drag(find.byType(PageView), const Offset(-800, 0), kind: PointerDeviceKind.mouse);
        await tester.pump(const Duration(seconds: 1));
      }
      await expectLater(find.byType(WallDisplay), matchesGoldenFile('goldens/wall_page_$page.png'));
    });
  }
}

class _NoPlugs extends TuyaPlugStore {
  _NoPlugs() : super(SecretsStore(Directory.systemTemp));
  @override
  Future<List<PlugConfig>> configs() async => const [];
}

class _NoCast extends CastDevicesStore {
  @override
  Future<List<CastDevice>> scan({Duration window = const Duration(seconds: 6)}) async => const [];
}
