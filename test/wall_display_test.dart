import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_clock/features/alarms/alarms_bloc.dart';
import 'package:smart_clock/features/calendar/calendar_bloc.dart';
import 'package:smart_clock/features/calendar/calendar_store.dart';
import 'package:smart_clock/features/charge_control/charge_control_bloc.dart';
import 'package:smart_clock/features/charge_control/charge_control_store.dart';
import 'package:smart_clock/shared/secrets.dart';
import 'package:smart_clock/features/clock/clock_bloc.dart';
import 'package:smart_clock/features/controls/controls_bloc.dart';
import 'package:smart_clock/features/device_battery/device_battery_bloc.dart';
import 'package:smart_clock/features/device_battery/device_battery_store.dart';
import 'package:smart_clock/features/diagnostics/diagnostics_bloc.dart';
import 'package:smart_clock/features/diagnostics/diagnostics_store.dart';
import 'package:smart_clock/features/display/display_bloc.dart';
import 'package:smart_clock/features/display/display_store.dart';
import 'package:smart_clock/features/display/view/night_overlay.dart';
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
import 'package:smart_clock/features/settings/view/settings_page.dart';
import 'package:smart_clock/features/speaker/speaker_bloc.dart';
import 'package:smart_clock/features/speaker/speaker_store.dart';
import 'package:smart_clock/features/timers/timers_bloc.dart';
import 'package:smart_clock/features/todo/todo_bloc.dart';
import 'package:smart_clock/features/weather/weather_bloc.dart';
import 'package:smart_clock/features/weather/weather_store.dart';
import 'package:smart_clock/main.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;

class _MockStorage extends Mock implements Storage {}

class _MockSpeakerStore extends Mock implements SpeakerStore {}

void main() {
  setUpAll(tzdata.initializeTimeZones);
  testWidgets('wall display lays out and animates without errors', (tester) async {
    final font = FontLoader('RobotoFlex')
      ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/RobotoFlex.ttf').readAsBytesSync())));
    await font.load();
    final storage = _MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
    final speaker = _MockSpeakerStore();
    when(() => speaker.status).thenAnswer((_) => const Stream.empty());
    when(speaker.discover).thenAnswer((_) async => null);
    when(speaker.disconnect).thenAnswer((_) async {});
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => SettingsBloc(const SettingsStore())),
        BlocProvider(create: (_) => DiagnosticsBloc(DiagnosticsStore(Directory.systemTemp))),
        BlocProvider(create: (_) => ClockBloc()),
        BlocProvider(create: (_) => WeatherBloc(const SampleWeatherStore())..add(const WeatherLocationsSet(47.7, 10.3, 12.9, 77.5))),
        BlocProvider(create: (_) => SensorBloc(const SampleSensorStore())),
        BlocProvider(create: (_) => SpeakerBloc(speaker)),
        BlocProvider(create: (_) => DockBloc(const DockStore())),
        BlocProvider(create: (_) => AlarmsBloc()),
        BlocProvider(create: (_) => TimersBloc()),
        BlocProvider(create: (_) => TodoBloc()),
        BlocProvider(create: (_) => ControlsBloc()),
        BlocProvider(create: (_) => CalendarBloc(CalendarStore(SecretsStore(Directory.systemTemp.createTempSync())))..add(const CalendarRequested())),
        BlocProvider(create: (_) => MessagesBloc(MessagesStore(SecretsStore(Directory.systemTemp.createTempSync())))..add(const MessagesStarted())),
        BlocProvider(create: (_) => PanelBloc()),
        BlocProvider(create: (_) => NowPlayingBloc(const NowPlayingStore())),
        BlocProvider(create: (_) => DisplayBloc(const DisplayStore())),
        BlocProvider(create: (_) => DeviceBatteryBloc(DeviceBatteryStore())),
        BlocProvider(create: (_) => ChargeControlBloc(const ChargeControlStore())),
      ],
      child: const MaterialApp(home: WallDisplay()),
    ));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Bangalore · India'), findsOneWidget);
    expect(find.text('YouTube Music'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Swipe to the Today page (mouse drag works on Windows), then back after 60 s idle.
    expect(find.text('Hourly forecast unavailable'), findsNothing);
    await tester.drag(find.byType(PageView), const Offset(-800, 0), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(seconds: 1)); // Loop animations never settle
    expect(find.text('Hourly forecast unavailable'), findsOneWidget); // sample store has no hourly data
    await tester.pump(const Duration(seconds: 61));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Hourly forecast unavailable'), findsNothing);
    // Home page (sensor history), two pages over.
    await tester.drag(find.byType(PageView), const Offset(-800, 0), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(seconds: 1));
    await tester.drag(find.byType(PageView), const Offset(-800, 0), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Collecting...'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 61));
    await tester.pump(const Duration(seconds: 1));
    // Every tool panel opens and closes without layout errors.
    for (final tool in ['Alarms', 'Timers and stopwatch', 'Quick controls', 'To-do list', 'Night mode']) {
      await tester.tap(find.bySemanticsLabel(tool));
      await tester.pump(const Duration(milliseconds: 100)); // first frame of the slide-up
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: tool);
      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pump(const Duration(seconds: 1));
    }
    // Alarm editor, ringing overlay, night overlay.
    final ctx = tester.element(find.byType(WallDisplay));
    Future<void> settle() async {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    }

    await tester.tap(find.bySemanticsLabel('Timers and stopwatch'));
    await settle();
    await tester.tap(find.text('3 min'));
    await settle();
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle();
    await tester.tap(find.bySemanticsLabel('Close'));
    await settle();
    await tester.tap(find.bySemanticsLabel('Alarms'));
    await settle();
    await tester.tap(find.text('Weekend'));
    await settle();
    await tester.tap(find.text('Preview'));
    await settle();
    expect(find.text('Dismiss'), findsOneWidget);
    await tester.tap(find.text('Dismiss'));
    await settle();
    expect(find.text('Dismiss'), findsNothing);
    ctx.read<PanelBloc>().add(const PanelClosed());
    ctx.read<DisplayBloc>().add(const DisplayNightManualSet(true));
    await settle();
    expect(find.byType(NightOverlay), findsOneWidget);
    await tester.tapAt(const Offset(640, 400));
    await settle();
    expect(ctx.read<DisplayBloc>().state.night, isFalse);
    await tester.tap(find.text('App settings'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
