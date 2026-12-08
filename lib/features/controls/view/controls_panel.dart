import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../../cast_devices/cast_devices_bloc.dart';

/// Quick controls: every Google Home / Cast device on the LAN with mute and volume.
class ControlsPanel extends StatelessWidget {
  const ControlsPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<CastDevicesBloc>();
    final s = context.watch<CastDevicesBloc>().state;
    if (s.devices.isEmpty) {
      return Center(child: Text(s.scanning ? 'Searching...' : 'No Google Home devices found', style: flex(24, 500, kOutline)));
    }
    return ListView(
      children: [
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
