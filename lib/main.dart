import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;

import 'features/alarms/alarms_bloc.dart';
import 'features/alarms/view/ringing_overlay.dart';
import 'features/calendar/calendar_bloc.dart';
import 'features/calendar/calendar_store.dart';
import 'features/charge_control/charge_control_bloc.dart';
import 'features/charge_control/charge_control_store.dart';
import 'features/clock/clock_bloc.dart';
import 'features/clock/view/clock_cards.dart';
import 'features/device_battery/device_battery_bloc.dart';
import 'features/device_battery/device_battery_store.dart';
import 'features/device_battery/view/low_battery_banner.dart';
import 'features/diagnostics/diagnostics_bloc.dart';
import 'features/diagnostics/diagnostics_store.dart';
import 'features/display/display_bloc.dart';
import 'features/display/display_store.dart';
import 'features/display/view/idle_dimmer.dart';
import 'features/display/view/night_overlay.dart';
import 'features/dock/dock_bloc.dart';
import 'features/dock/dock_store.dart';
import 'features/dock/view/dock_bar.dart';
import 'features/messages/messages_bloc.dart';
import 'features/messages/messages_store.dart';
import 'features/messages/view/message_banner.dart';
import 'features/now_playing/now_playing_bloc.dart';
import 'features/now_playing/now_playing_store.dart';
import 'features/now_playing/view/now_playing_bar.dart';
import 'features/panel/panel_bloc.dart';
import 'features/panel/view/panel_sheet.dart';
import 'features/panel/view/tools_dock.dart';
import 'features/sensor/sensor_bloc.dart';
import 'features/settings/settings_bloc.dart';
import 'features/cast_devices/cast_devices_bloc.dart';
import 'features/cast_devices/cast_devices_store.dart';
import 'features/smart_plug/smart_plug_bloc.dart';
import 'features/speaker/speaker_bloc.dart';
import 'features/speaker/speaker_store.dart';
import 'features/settings/settings_store.dart';
import 'features/sensor/sensor_store.dart';
import 'features/sensor/view/sensor_history_panel.dart';
import 'features/sensor/view/sensor_strip.dart';
import 'features/timers/timers_bloc.dart';
import 'features/timers/view/timers_banner.dart';
import 'features/todo/todo_bloc.dart';
import 'features/weather/view/today_forecast.dart';
import 'features/weather/weather_bloc.dart';
import 'features/weather/weather_store.dart';
import 'shared/idle_pager.dart';
import 'shared/secrets.dart';
import 'shared/sound.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones(); // embedded 10-year database; refresh by rebuilding
  final support = await getApplicationSupportDirectory();
  final log = DiagnosticsStore(support);
  log.write(
    'I',
    'app start',
  ); // counting these in the soak shows silent restarts
  FlutterError.onError = (d) {
    if (kDebugMode) FlutterError.presentError(d);
    log.write('E', d.exceptionAsString(), d.stack);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (e, s) {
    log.write('E', e, s);
    return true;
  };
  final printer = debugPrint;
  debugPrint = (m, {wrapWidth}) {
    printer(m, wrapWidth: wrapWidth);
    if (m != null) log.write('D', m);
  };
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  HydratedBloc.storage = await HydratedStorage.build(
    storageDirectory: HydratedStorageDirectory(support.path),
  );
  runApp(SmartClockApp(log: log, secrets: SecretsStore(support)));
}

class SmartClockApp extends StatelessWidget {
  const SmartClockApp({super.key, required this.log, required this.secrets});

  final DiagnosticsStore log;
  final SecretsStore secrets;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: secrets),
        RepositoryProvider(
          create: (_) => SettingsStore(secrets),
        ), // the place picker searches through it
      ],
      child: _blocs(),
    );
  }

  Widget _blocs() {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (c) => SettingsBloc(c.read<SettingsStore>()),
        ), // first: others seed from it
        BlocProvider(create: (_) => DiagnosticsBloc(log)),
        BlocProvider(create: (_) => ClockBloc()),
        BlocProvider(
          create: (c) {
            final s = c.read<SettingsBloc>().state;
            // LocationsSet keeps a matching cache; Requested then refreshes it either way.
            return WeatherBloc(const OpenMeteoWeatherStore())
              ..add(
                WeatherLocationsSet(
                  s.homeLat,
                  s.homeLon,
                  s.worldLat,
                  s.worldLon,
                ),
              )
              ..add(const WeatherRequested());
          },
        ),
        BlocProvider(
          create: (c) =>
              SensorBloc(BleSensorStore(c.read<SecretsStore>()))
                ..add(const SensorRequested()),
        ),
        BlocProvider(
          create: (_) =>
              SpeakerBloc(SpeakerStore())..add(const SpeakerStarted()),
        ),
        BlocProvider(
          create: (_) =>
              CastDevicesBloc(CastDevicesStore())..add(const CastDevicesScanned()),
        ),
        BlocProvider(
          create: (c) =>
              SmartPlugBloc(TuyaPlugStore(c.read<SecretsStore>()))
                ..add(const SmartPlugStarted()),
        ),
        BlocProvider(create: (_) => DockBloc(const DockStore())),
        BlocProvider(create: (_) => AlarmsBloc()),
        BlocProvider(create: (_) => TimersBloc()),
        BlocProvider(create: (_) => TodoBloc()),
        BlocProvider(
          create: (c) =>
              CalendarBloc(CalendarStore(c.read<SecretsStore>()))
                ..add(const CalendarRequested()),
        ),
        BlocProvider(
          create: (c) =>
              MessagesBloc(MessagesStore(c.read<SecretsStore>()))
                ..add(const MessagesStarted()),
        ),
        BlocProvider(create: (_) => PanelBloc()),
        BlocProvider(
          create: (_) =>
              NowPlayingBloc(const NowPlayingStore())
                ..add(const NowPlayingStarted()),
        ),
        BlocProvider(
          create: (c) {
            final s = c.read<SettingsBloc>().state;
            return DisplayBloc(const DisplayStore())
              ..add(
                DisplayScheduleSet(
                  s.nightStartMin,
                  s.nightEndMin,
                  s.nightBrightness,
                ),
              )
              ..add(DisplayOrbitSet(s.burnInOrbit))
              ..add(DisplayAutoSet(s.nightAuto));
          },
        ),
        BlocProvider(
          create: (_) =>
              ChargeControlBloc(const ChargeControlStore())
                ..add(const ChargeControlStarted()),
        ),
        BlocProvider(
          create: (c) {
            final s = c.read<SettingsBloc>().state;
            return DeviceBatteryBloc(DeviceBatteryStore())
              ..add(DeviceBatteryThresholdsSet(s.lowBatteryPct, s.overheatC))
              ..add(const DeviceBatteryRequested());
          },
        ),
      ],
      child: MultiBlocListener(
        listeners: [
          BlocListener<ClockBloc, ClockState>(
            listenWhen: (a, b) => a.now.minute != b.now.minute,
            listener: (c, s) =>
                c.read<DisplayBloc>().add(DisplayMinuteTicked(s.now)),
          ),
          BlocListener<SettingsBloc, SettingsState>(
            listenWhen: (a, b) =>
                a.nightStartMin != b.nightStartMin ||
                a.nightEndMin != b.nightEndMin ||
                a.nightBrightness != b.nightBrightness,
            listener: (c, s) => c.read<DisplayBloc>().add(
              DisplayScheduleSet(
                s.nightStartMin,
                s.nightEndMin,
                s.nightBrightness,
              ),
            ),
          ),
          BlocListener<ClockBloc, ClockState>(
            listenWhen: (a, b) => a.now.minute != b.now.minute,
            listener: (c, s) =>
                c.read<AlarmsBloc>().add(AlarmMinuteTicked(s.now)),
          ),
          BlocListener<ClockBloc, ClockState>(
            listenWhen: (a, b) => a.now != b.now,
            listener: (c, _) => c.read<TimersBloc>().add(const TimersTicked()),
          ),
          BlocListener<AlarmsBloc, AlarmsState>(
            listenWhen: (a, b) => a.ringing == null && b.ringing != null,
            listener: (c, _) => c.read<PanelBloc>().add(const PanelClosed()),
          ),
          BlocListener<SettingsBloc, SettingsState>(
            listenWhen: (a, b) =>
                a.homeLat != b.homeLat ||
                a.homeLon != b.homeLon ||
                a.worldLat != b.worldLat ||
                a.worldLon != b.worldLon,
            listener: (c, s) => c.read<WeatherBloc>().add(
              WeatherLocationsSet(s.homeLat, s.homeLon, s.worldLat, s.worldLon),
            ),
          ),
          BlocListener<SettingsBloc, SettingsState>(
            listenWhen: (a, b) => a.nightAuto != b.nightAuto,
            listener: (c, s) =>
                c.read<DisplayBloc>().add(DisplayAutoSet(s.nightAuto)),
          ),
          BlocListener<SettingsBloc, SettingsState>(
            listenWhen: (a, b) => a.burnInOrbit != b.burnInOrbit,
            listener: (c, s) =>
                c.read<DisplayBloc>().add(DisplayOrbitSet(s.burnInOrbit)),
          ),
          BlocListener<SettingsBloc, SettingsState>(
            listenWhen: (a, b) =>
                a.lowBatteryPct != b.lowBatteryPct ||
                a.overheatC != b.overheatC,
            listener: (c, s) => c.read<DeviceBatteryBloc>().add(
              DeviceBatteryThresholdsSet(s.lowBatteryPct, s.overheatC),
            ),
          ),
          BlocListener<DeviceBatteryBloc, DeviceBatteryState>(
            listenWhen: (a, b) => a.overheat != b.overheat,
            listener: (c, s) =>
                c.read<DisplayBloc>().add(DisplayOverheatChanged(s.overheat)),
          ),
          BlocListener<DeviceBatteryBloc, DeviceBatteryState>(
            listenWhen: (a, b) =>
                a.plugged != b.plugged ||
                a.currentMa != b.currentMa ||
                a.level != b.level,
            listener: (c, s) => c.read<ChargeControlBloc>().add(
              ChargeControlBatteryChanged(
                level: s.level,
                plugged: s.plugged,
                currentMa: s.currentMa,
              ),
            ),
          ),
          BlocListener<SensorBloc, SensorState>(
            listenWhen: (a, b) => b.lowRooms.difference(a.lowRooms).isNotEmpty,
            listener: (c, _) {
              if (!c.read<DisplayBloc>().state.night) chime('sensor_low');
            },
          ),
          BlocListener<DisplayBloc, DisplayState>(
            listenWhen: (a, b) => a.night != b.night,
            listener: (c, s) => c.read<DeviceBatteryBloc>().add(
              DeviceBatteryNightChanged(s.night),
            ),
          ),
          BlocListener<DisplayBloc, DisplayState>(
            listenWhen: (a, b) => a.night != b.night,
            listener: (c, s) =>
                c.read<MessagesBloc>().add(MessagesNightChanged(s.night)),
          ),
          // Phone config applied: tell the blocs whose secrets changed to reload.
          BlocListener<SettingsBloc, SettingsState>(
            listenWhen: (a, b) => a.configRevision != b.configRevision,
            listener: (c, s) {
              for (final k in s.appliedKeys) {
                switch (k) {
                  case 'sensors':
                    c.read<SensorBloc>().add(const SensorRequested());
                  case 'ics_url':
                    c.read<CalendarBloc>().add(const CalendarRequested());
                  case 'ntfy_url' || 'ntfy_token':
                    c.read<MessagesBloc>().add(const MessagesStarted());
                  case 'tuya_plugs':
                    c.read<SmartPlugBloc>()
                      ..add(const SmartPlugStarted())
                      ..add(const SmartPlugScanned());
                  case _ when k.startsWith('speaker_host:'):
                    c.read<SpeakerBloc>().add(SpeakerHostSet(k.substring(13)));
                }
              }
            },
          ),
        ],
        child: MaterialApp(
          title: 'Smart Clock',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF141218),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFFD0BCFF),
              brightness: Brightness.dark,
              primary: const Color(0xFFD0BCFF),
              secondary: const Color(0xFFEFB8C8),
              tertiary: const Color(0xFFB4E5BC),
              surface: const Color(0xFF1A181F),
              surfaceContainerHighest: const Color(0xFF2B2930),
            ),
            fontFamily: 'RobotoFlex',
            textTheme: Typography.material2021().white.apply(
              fontFamily: 'RobotoFlex',
              bodyColor: const Color(0xFFE6E0E9),
              displayColor: const Color(0xFFE6E0E9),
            ),
          ),
          home: const WallDisplay(),
        ),
      ),
    );
  }
}

/// Lays out the 1280x800 design and scales it to the screen.
class WallDisplay extends StatelessWidget {
  const WallDisplay({super.key});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return BlocSelector<DisplayBloc, DisplayState, bool>(
      selector: (s) => s.dim,
      builder: (context, dim) => MediaQuery(
        // Night/overheat: freeze the Loop animations (reuses the reduced-motion path).
        data: mq.copyWith(disableAnimations: mq.disableAnimations || dim),
        child: IdleDimmer(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _wall(),
              if (dim)
                const IgnorePointer(
                  child: ColoredBox(color: Color(0x80000000)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _wall() {
    return Scaffold(
      body: ColoredBox(
        color: const Color(0xFF141218),
        child: SizedBox.expand(
          child: FittedBox(
            child: SizedBox(
              width: 1280,
              height: 800,
              child: Stack(
                children: [
                  BlocSelector<DisplayBloc, DisplayState, int>(
                    selector: (s) => s.shift,
                    builder: (_, i) => Transform.translate(
                      offset: orbitOffsets[i],
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 28,
                        ),
                        child: Column(
                          spacing: 16,
                          children: [
                            Expanded(
                              child: IdlePager(
                                pages: [
                                  Row(
                                    spacing: 16,
                                    children: [
                                      Expanded(flex: 175, child: LocalCard()),
                                      Expanded(
                                        flex: 100,
                                        child: Column(
                                          spacing: 16,
                                          children: [
                                            Expanded(child: WorldCard()),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  TodayPage(),
                                  SensorHistoryPanel(),
                                ],
                              ),
                            ),
                            SizedBox(
                              height: 140,
                              child: Row(
                                spacing: 12,
                                children: [DockBar(), ToolsDock(), Expanded(child: NowPlayingBar())],
                              ),
                            ),
                            SizedBox(height: 76, child: SensorStrip()),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const PanelSheet(),
                  const NightOverlay(),
                  const LowBatteryBanner(),
                  const RingingOverlay(),
                  const TimersBanner(),
                  const MessageBanner(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Page 1: the next hours (agenda and timers join here later).
class TodayPage extends StatelessWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context) => const TodayForecast();
}
