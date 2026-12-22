import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../smart_plug_bloc.dart';

/// Settings section: plug list, LAN scan, paste devices.json, remove. Stored keys are never shown.
class SmartPlugSettings extends StatelessWidget {
  const SmartPlugSettings({super.key});

  Future<void> _paste(BuildContext context) async {
    final bloc = context.read<SmartPlugBloc>();
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add plugs (paste devices.json)'),
        content: TextField(controller: c, maxLines: 8, autocorrect: false, decoration: const InputDecoration(hintText: '[{"name":..,"id":..,"key":..}]')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true) bloc.add(SmartPlugConfigSaved(c.text));
    c.dispose();
  }

  Future<void> _remove(BuildContext context, Plug p) async {
    final bloc = context.read<SmartPlugBloc>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Remove ${p.name}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) bloc.add(SmartPlugRemoved(p.id));
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<SmartPlugBloc, SmartPlugState>(
        builder: (context, s) => Column(
          children: [
            for (final p in s.plugs)
              ListTile(
                title: Text(p.name),
                subtitle: Text(!p.online ? 'Offline' : p.watts == null ? 'Online' : 'Online · ${p.watts!.toStringAsFixed(1)} W'),
                trailing: IconButton(
                  tooltip: 'Remove ${p.name}',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _remove(context, p),
                ),
              ),
            if (s.error case final m?) ListTile(dense: true, title: Text(m)),
            ListTile(
              title: const Text('Scan LAN for plugs'),
              onTap: s.scanning ? null : () => context.read<SmartPlugBloc>().add(const SmartPlugScanned()),
            ),
            if (s.scanning) const LinearProgressIndicator(),
            ListTile(
              title: const Text('Add plugs (paste devices.json)'),
              subtitle: const Text('Easier from your phone: Configure from phone'),
              onTap: () => _paste(context),
            ),
          ],
        ),
      );
}
