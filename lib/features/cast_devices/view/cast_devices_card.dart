import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../cast_devices_bloc.dart';

/// Home page card: Google Home / Cast devices found on the LAN. Refresh rescans.
class CastDevicesCard extends StatelessWidget {
  const CastDevicesCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<CastDevicesBloc>().state;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: kSurfaceHi, borderRadius: BorderRadius.circular(40)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.home_rounded, color: kPrimary),
            const SizedBox(width: 12),
            Expanded(child: Text('Google Home', style: flex(20, 600, kMuted))),
            s.scanning
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3))
                : IconButton(
                    tooltip: 'Rescan',
                    icon: const Icon(Icons.refresh, color: kMuted),
                    onPressed: () => context.read<CastDevicesBloc>().add(const CastDevicesScanned()),
                  ),
          ]),
          const SizedBox(height: 8),
          Expanded(
            child: s.devices.isEmpty
                ? Center(child: Text(s.scanning ? 'Searching...' : 'No devices found', style: flex(18, 500, kOutline)))
                : ListView(children: [
                    for (final d in s.devices)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(_icon(d.model), color: kPrimary),
                        title: Text(d.name, style: flex(18, 600, Colors.white), overflow: TextOverflow.ellipsis),
                        subtitle: Text('${d.model} · ${d.host}', style: flex(14, 500, kMuted), overflow: TextOverflow.ellipsis),
                      ),
                  ]),
          ),
        ],
      ),
    );
  }
}

IconData _icon(String model) {
  final m = model.toLowerCase();
  if (m.contains('hub') || m.contains('display')) return Icons.tablet_mac;
  if (m.contains('chromecast') || m.contains('tv') || m.contains('bravia')) return Icons.tv;
  if (m.contains('group')) return Icons.speaker_group;
  return Icons.speaker;
}
