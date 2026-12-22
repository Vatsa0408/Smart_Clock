import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../charge_control/charge_control_bloc.dart';
import '../../calendar/calendar_bloc.dart';
import '../../diagnostics/diagnostics_bloc.dart';
import '../../messages/messages_bloc.dart';
import '../../now_playing/now_playing_bloc.dart';
import '../../sensor/sensor_bloc.dart';
import '../../smart_plug/view/smart_plug_settings.dart';
import '../../sensor/sensor_store.dart';
import '../settings_bloc.dart';
import 'place_picker.dart';

/// Hidden settings. Closes itself after 2 minutes without a touch, so it never hides the clock.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Timer? _idle;
  late final SettingsBloc _settings;

  void _restart() {
    _idle?.cancel();
    _idle = Timer(const Duration(minutes: 2), () {
      // The phone form needs the page open: stay while the config server runs.
      if (mounted && _settings.state.configUrl.isEmpty) Navigator.of(context).maybePop();
    });
  }

  @override
  void initState() {
    super.initState();
    _settings = context.read<SettingsBloc>();
    _restart();
  }

  @override
  void dispose() {
    _idle?.cancel();
    _settings.add(const SettingsPhoneConfigStopped());
    super.dispose();
  }

  static String _hm(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  Future<int?> _pick(BuildContext context, int current) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    return t == null ? null : t.hour * 60 + t.minute;
  }

  static String _protectStatus(ChargeControlState c) => switch (c.status) {
    _ when !c.serviceEnabled => 'Enable the accessibility service',
    ProtectStatus.switching => 'Switching, the tablet restarts',
    ProtectStatus.failed => 'Change did not apply',
    ProtectStatus.serviceOff => 'Enable the accessibility service',
    _ => 'Accessibility service enabled',
  };

  Future<void> _fix(BuildContext context, bool on) async {
    final bloc = context.read<ChargeControlBloc>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        content: const Text('This restarts the tablet (about 1 min). Continue?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Continue')),
        ],
      ),
    );
    if (ok == true) bloc.add(ChargeControlProtectWanted(on));
  }

  /// MAC and bindkey dialog. The stored key is never shown; an empty key field keeps it.
  Future<void> _editSensor(BuildContext context, RoomSensor r) async {
    final sensors = context.read<SensorBloc>();
    final mac = TextEditingController(text: r.mac), key = TextEditingController();
    final ok = await showDialog<bool?>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final macOk = isMac(mac.text);
          final keyOk = key.text.isEmpty ? r.configured : isBindkey(key.text);
          return AlertDialog(
            title: Text(r.name),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: mac,
                  decoration: const InputDecoration(labelText: 'MAC (A4:C1:38:..)'),
                  onChanged: (_) => set(() {}),
                ),
                TextField(
                  controller: key,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: r.configured ? 'Bindkey (empty keeps current)' : 'Bindkey (32 hex)',
                  ),
                  onChanged: (_) => set(() {}),
                ),
              ],
            ),
            actions: [
              if (r.configured) TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Remove')),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              TextButton(
                onPressed: macOk && keyOk ? () => Navigator.pop(ctx, true) : null,
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == null) return;
    sensors.add(SensorConfigSaved(r.name, ok ? mac.text.trim() : '', ok ? key.text.trim() : ''));
  }

  /// Secret iCal URL dialog. The stored URL is never shown; Save with an empty field removes the calendar.
  Future<void> _editCalendar(BuildContext context) async {
    final cal = context.read<CalendarBloc>();
    final url = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Calendar'),
        content: TextField(
          controller: url,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Secret iCal address (https:// or webcal://)'),
        ),
        actions: [
          if (cal.state.configured) TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Remove')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == null) return;
    final u = url.text.trim();
    if (ok && !RegExp(r'^(https|webcal)://', caseSensitive: false).hasMatch(u)) return;
    cal.add(CalendarUrlSaved(ok ? u : ''));
  }

  /// ntfy topic URL + token dialog. Stored values are never shown; Save with an empty URL removes the topic.
  Future<void> _editMessages(BuildContext context) async {
    final msgs = context.read<MessagesBloc>();
    final url = TextEditingController(), token = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Messages (ntfy)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: url,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Topic URL (https://ntfy.sh/<long-random-topic>)'),
                onChanged: (_) => set(() {}),
              ),
              TextField(
                controller: token,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Access token (optional)'),
              ),
              TextButton(
                onPressed: () => set(() => url.text = 'https://ntfy.sh/${_topic()}'),
                child: const Text('Generate random topic'),
              ),
            ],
          ),
          actions: [
            if (msgs.state.configured) TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Remove')),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            TextButton(
              onPressed: RegExp(r'^https://', caseSensitive: false).hasMatch(url.text.trim()) ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == null) return;
    msgs.add(MessagesConfigSaved(ok ? url.text.trim() : '', ok ? token.text.trim() : null));
  }

  /// 24 random base32 characters.
  static String _topic() {
    final r = Random.secure();
    return String.fromCharCodes([for (var i = 0; i < 24; i++) 'abcdefghijklmnopqrstuvwxyz234567'.codeUnitAt(r.nextInt(32))]);
  }

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<SettingsBloc>();
    return Listener(
      onPointerDown: (_) => _restart(),
      child: Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: BlocBuilder<SettingsBloc, SettingsState>(
          builder: (context, s) => ListView(
            children: [
              const _Header('Places'),
              ListTile(
                title: const Text('Home city (weather)'),
                subtitle: Text(s.homeLabel),
                onTap: () async {
                  final p = await pickPlace(context, needsZone: false);
                  if (p != null) bloc.add(SettingsHomePlaceSet(p));
                },
              ),
              ListTile(
                title: const Text('Second city (world clock)'),
                subtitle: Text(s.worldLabel),
                onTap: () async {
                  final p = await pickPlace(context, needsZone: true);
                  if (p != null) bloc.add(SettingsWorldPlaceSet(p));
                },
              ),
              const _Header('Calendar'),
              BlocBuilder<CalendarBloc, CalendarState>(
                builder: (context, c) => ListTile(
                  title: Text(c.configured ? 'Calendar address set' : 'Add calendar (secret iCal address)'),
                  onTap: () => _editCalendar(context),
                ),
              ),
              const _Header('Messages'),
              BlocBuilder<MessagesBloc, MessagesState>(
                builder: (context, m) => Column(
                  children: [
                    ListTile(
                      title: Text(m.configured ? 'ntfy topic set${m.connected ? ' · connected' : ''}' : 'Add ntfy topic'),
                      onTap: () => _editMessages(context),
                    ),
                    for (final x in m.messages.reversed.take(5))
                      ListTile(dense: true, title: Text(x.title == null ? x.body : '${x.title}: ${x.body}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                ),
              ),
              const _Header('Smart plugs'),
              const SmartPlugSettings(),
              const _Header('Configure from phone'),
              ListTile(
                title: Text(s.configUrl.isEmpty ? 'Start (phone must be on the same Wi-Fi)' : s.configUrl),
                subtitle: s.configUrl.isEmpty ? null : const Text('Open this address on your phone. Plain HTTP; stops after one save or 5 min. Tap to stop.'),
                onTap: () => bloc.add(s.configUrl.isEmpty ? const SettingsPhoneConfigStarted() : const SettingsPhoneConfigStopped()),
              ),
              const _Header('Sensors'),
              BlocBuilder<SensorBloc, SensorState>(
                builder: (context, n) => Column(
                  children: [
                    for (final r in n.rooms)
                      ListTile(
                        title: Text(r.name),
                        subtitle: Text(r.configured ? '${r.mac} · key set' : 'Not configured'),
                        onTap: () => _editSensor(context, r),
                      ),
                    for (final r in n.rooms)
                      ListTile(
                        title: Text('${r.name} calibration'),
                        subtitle: Text(
                          '${s.offsetFor(r.name).$1.toStringAsFixed(1)} °C · ${s.offsetFor(r.name).$2.round()} % RH',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final (lbl, dT, dH) in [('T-', -.1, 0.0), ('T+', .1, 0.0), ('H-', 0.0, -1.0), ('H+', 0.0, 1.0)])
                              TextButton(
                                onPressed: () => bloc.add(
                                  SettingsSensorOffsetSet(r.name, s.offsetFor(r.name).$1 + dT, s.offsetFor(r.name).$2 + dH),
                                ),
                                child: Text(lbl),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              SwitchListTile(
                title: const Text('Fahrenheit'),
                value: s.fahrenheit,
                onChanged: (v) => bloc.add(SettingsFahrenheitToggled(v)),
              ),
              const _Header('Night'),
              ListTile(
                title: const Text('Start'),
                trailing: Text(_hm(s.nightStartMin)),
                onTap: () async {
                  final m = await _pick(context, s.nightStartMin);
                  if (m != null) {
                    bloc.add(SettingsNightScheduleChanged(startMin: m));
                  }
                },
              ),
              ListTile(
                title: const Text('End'),
                trailing: Text(_hm(s.nightEndMin)),
                onTap: () async {
                  final m = await _pick(context, s.nightEndMin);
                  if (m != null) {
                    bloc.add(SettingsNightScheduleChanged(endMin: m));
                  }
                },
              ),
              ListTile(
                title: Text(
                  'Night brightness ${(s.nightBrightness * 100).round()}%',
                ),
                subtitle: Slider(
                  min: 0.02,
                  max: 0.5,
                  value: s.nightBrightness.clamp(0.02, 0.5),
                  onChanged: (v) =>
                      bloc.add(SettingsNightScheduleChanged(brightness: v)),
                ),
              ),
              const _Header('Battery'),
              ListTile(
                title: Text('Low battery warning at ${s.lowBatteryPct}%'),
                subtitle: Slider(
                  min: 5,
                  max: 50,
                  divisions: 45,
                  value: s.lowBatteryPct.toDouble().clamp(5, 50),
                  onChanged: (v) =>
                      bloc.add(SettingsLowBatteryChanged(v.round())),
                ),
              ),
              ListTile(
                title: Text('Overheat guard at ${s.overheatC.round()} °C'),
                subtitle: Slider(
                  min: 38,
                  max: 55,
                  divisions: 17,
                  value: s.overheatC.clamp(38.0, 55.0),
                  onChanged: (v) => bloc.add(SettingsOverheatChanged(v)),
                ),
              ),
              BlocBuilder<ChargeControlBloc, ChargeControlState>(
                builder: (context, c) => c.protectOn == null
                    ? const SizedBox.shrink() // Windows, or not read yet
                    : Column(
                        children: [
                          const _Header('Battery protection'),
                          SwitchListTile(
                            title: const Text('Keep Protect battery ON (holds charge at about 85%)'),
                            value: s.keepProtect,
                            onChanged: (v) => bloc.add(SettingsKeepProtectToggled(v)),
                          ),
                          ListTile(
                            title: Text('Protect battery is ${c.protectOn! ? 'ON' : 'OFF'}'),
                            subtitle: Text(_protectStatus(c)),
                            trailing: c.protectOn != s.keepProtect && c.status != ProtectStatus.switching
                                ? FilledButton(
                                    onPressed: () => _fix(context, s.keepProtect),
                                    child: Text(s.keepProtect ? 'Fix' : 'Turn off'),
                                  )
                                : null,
                          ),
                          ListTile(
                            title: const Text('Open Accessibility settings'),
                            onTap: () => context.read<ChargeControlBloc>().add(const ChargeControlAccessibilityOpened()),
                          ),
                        ],
                      ),
              ),
              const _Header('Display'),
              SwitchListTile(
                title: const Text('Burn-in orbit (shift picture 4 px every 5 min)'),
                value: s.burnInOrbit,
                onChanged: (v) => bloc.add(SettingsBurnInToggled(v)),
              ),
              if (Platform.isAndroid) ...[
                const _Header('Now playing'),
                BlocBuilder<NowPlayingBloc, NowPlayingState>(
                  builder: (context, n) => ListTile(
                    title: Text(switch (n.access) {
                      NowPlayingAccess.granted => 'Notification access granted',
                      NowPlayingAccess.unsupported => 'Not supported on this device',
                      _ => 'Grant notification access',
                    }),
                    onTap: n.access == NowPlayingAccess.denied || n.access == NowPlayingAccess.unknown
                        ? () => context.read<NowPlayingBloc>().add(const NowPlayingAccessRequested())
                        : null,
                  ),
                ),
                const _Header('System'),
                ListTile(
                  title: const Text('Choose home app (leave launcher mode)'),
                  onTap: () => bloc.add(const SettingsHomeAppPickerOpened()),
                ),
                ListTile(
                  title: const Text('Android settings'),
                  onTap: () => bloc.add(const SettingsAndroidSettingsOpened()),
                ),
              ],
              const _Header('Diagnostics'),
              BlocBuilder<DiagnosticsBloc, DiagnosticsState>(
                builder: (context, d) => ExpansionTile(
                  title: const Text('Log'),
                  onExpansionChanged: (open) {
                    if (open) {
                      context.read<DiagnosticsBloc>().add(const DiagnosticsOpened());
                    }
                  },
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: SelectableText(
                        d.lines.isEmpty ? '(empty)' : d.lines.join('\n'),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.read<DiagnosticsBloc>().add(
                        const DiagnosticsCleared(),
                      ),
                      child: const Text('Clear log'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.primary),
    ),
  );
}
