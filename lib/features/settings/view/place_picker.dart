import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../settings_store.dart';

/// Search dialog: type a city, pick a result. Search results are transient UI state, so no bloc event.
Future<Place?> pickPlace(BuildContext context, {required bool needsZone}) => showDialog<Place>(
      context: context,
      builder: (_) => RepositoryProvider.value(
        value: context.read<SettingsStore>(),
        child: _PlacePicker(needsZone: needsZone),
      ),
    );

class _PlacePicker extends StatefulWidget {
  const _PlacePicker({required this.needsZone});
  final bool needsZone;

  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  List<Place> _results = const [];
  String? _msg;
  int _seq = 0; // drops answers to outdated queries

  Future<void> _search(String q) async {
    final seq = ++_seq;
    try {
      final r = await context.read<SettingsStore>().searchPlaces(q);
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = r;
        _msg = q.trim().length < 2 ? null : (r.isEmpty ? 'No place found' : null);
      });
    } catch (_) {
      if (mounted && seq == _seq) setState(() => _msg = 'Search failed. Check the network.');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Search city'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                autofocus: true,
                decoration: const InputDecoration(hintText: 'City name'),
                onSubmitted: _search,
                onChanged: _search,
              ),
              if (_msg != null) Padding(padding: const EdgeInsets.all(12), child: Text(_msg!)),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final p in _results)
                      ListTile(
                        title: Text(p.label),
                        subtitle: widget.needsZone && p.zone == null ? const Text('No time zone for this place') : null,
                        enabled: !widget.needsZone || p.zone != null,
                        onTap: () => Navigator.of(context).pop(p),
                      ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Search data: GeoNames via Open-Meteo', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel'))],
      );
}
