import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../../cast_devices/cast_devices_bloc.dart';
import '../../smart_plug/smart_plug_bloc.dart';

/// Quick controls: smart plugs (Tuya LAN) and Google Home / Cast devices with mute and volume.
class ControlsPanel extends StatefulWidget {
  const ControlsPanel({super.key});

  @override
  State<ControlsPanel> createState() => _ControlsPanelState();
}

class _ControlsPanelState extends State<ControlsPanel> {
  @override
  void initState() {
    super.initState();
    context.read<SmartPlugBloc>().add(const SmartPlugRefreshed()); // fresh state on open
  }

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<CastDevicesBloc>();
    final s = context.watch<CastDevicesBloc>().state;
    final plug = context.watch<SmartPlugBloc>().state;
    if (s.devices.isEmpty && plug.plugs.isEmpty) {
      return Center(
        child: Text(
          s.scanning ? 'Searching...' : 'No devices found\nAdd smart plugs in Settings',
          textAlign: TextAlign.center,
          style: flex(24, 500, kOutline),
        ),
      );
    }
    return ListView(
      children: [
        if (plug.error case final m?)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(m, style: flex(18, 500, kOutline))),
        for (final p in plug.plugs) _PlugTile(p),
        for (final d in s.devices)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
            decoration: BoxDecoration(color: kSurfaceHi, borderRadius: BorderRadius.circular(40)),
            child: Row(children: [
              Expanded(
                flex: 2,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.name, style: flex(25, 600, kText, height: 1.1), overflow: TextOverflow.ellipsis),
                  Text(d.model, style: flex(18, 500, kMuted), overflow: TextOverflow.ellipsis),
                ]),
              ),
              Expanded(
                flex: 3,
                child: Slider(
                  value: (d.volume ?? 0).clamp(0.0, 1.0),
                  divisions: 20,
                  onChanged: d.volume == null ? null : (v) => bloc.add(CastVolumeSet(d.host, v)),
                ),
              ),
              IconButton(
                tooltip: d.muted ? 'Unmute ${d.name}' : 'Mute ${d.name}',
                iconSize: 36,
                icon: Icon(d.muted ? Icons.volume_off : Icons.volume_up),
                onPressed: d.volume == null ? null : () => bloc.add(CastMuteToggled(d.host)),
              ),
            ]),
          ),
      ],
    );
  }
}

class _PlugTile extends StatelessWidget {
  const _PlugTile(this.p);
  final Plug p;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: p.online ? 1 : 0.5,
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
          decoration: BoxDecoration(color: kSurfaceHi, borderRadius: BorderRadius.circular(40)),
          child: Row(children: [
            Icon(p.on ? Icons.power : Icons.power_off, size: 36),
            const SizedBox(width: 18),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: flex(25, 600, kText, height: 1.1), overflow: TextOverflow.ellipsis),
                Text(
                  !p.online ? 'Offline' : p.watts == null ? 'Smart plug' : '${p.watts!.toStringAsFixed(1)} W',
                  style: flex(18, 500, kMuted),
                ),
              ]),
            ),
            Transform.scale(
              scale: 1.4, // big target on a wall tablet
              child: Switch(
                value: p.on,
                onChanged: (v) => context.read<SmartPlugBloc>().add(SmartPlugSwitched(p.id, v)), // tap also retries offline
              ),
            ),
          ]),
        ),
      );
}
