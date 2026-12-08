import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../../clock/clock_bloc.dart';
import '../../settings/settings_bloc.dart';
import '../sensor_bloc.dart';
import '../sensor_store.dart';

const _staleAfter = Duration(minutes: 30);

class SensorStrip extends StatelessWidget {
  const SensorStrip({super.key});

  @override
  Widget build(BuildContext context) {
    // Rebuild once a minute (reuses the clock ticker) so stale readings expire.
    context.select((ClockBloc b) => b.state.now.minute);
    final rooms = context.select((SensorBloc b) => b.state.rooms);
    final now = DateTime.now();

    return Row(
      children: [
        for (final (i, r) in rooms.indexed) ...[
          if (i > 0) const SizedBox(width: 16),
          Expanded(
            child: Rise(
              key: ValueKey(r.name),
              delay: Duration(milliseconds: 600 + 100 * i),
              duration: const Duration(milliseconds: 800),
              child: _RoomCard(r, age: r.seenAt == null ? null : now.difference(r.seenAt!)),
            ),
          ),
        ],
      ],
    );
  }
}

class _RoomCard extends StatelessWidget {
  const _RoomCard(this.room, {required this.age});
  final RoomSensor room;

  /// null = never seen.
  final Duration? age;

  @override
  Widget build(BuildContext context) {
    final stale = age == null || age! >= _staleAfter;
    final (dT, dH) = context.select((SettingsBloc b) => b.state.offsetFor(room.name));
    final f = context.select((SettingsBloc b) => b.state.fahrenheit);
    final t = room.temperature == null ? null : room.temperature! + dT;
    final h = room.humidity == null ? null : (room.humidity! + dH).clamp(0, 100).toDouble();
    final value = flex(30, 600, Colors.white, em: -.02, height: 1, tabular: true);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 26),
      decoration: BoxDecoration(
        color: const Color(0xFF211F26),
        borderRadius: BorderRadius.circular(38),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(stale && age != null ? '${room.name} · ${ageLabel(age!)}' : room.name, style: flex(17, 600, const Color(0xFFCAC4D0), height: 1), overflow: TextOverflow.ellipsis),
              ),
              if (room.lowBattery)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(Icons.battery_alert, size: 18, color: Color(0xFFF44336), semanticLabel: 'Sensor battery low'),
                ),
              if (h != null && needsVentilation(h))
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(Icons.water_drop, size: 16, color: Color(0xFF90CAF9), semanticLabel: 'Ventilate'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Opacity(
            opacity: stale ? .45 : 1,
            child: Row(
            children: [
              Loop(
                builder: (_, s) => Transform.scale(
                  scale: 1 + .15 * wave(s, 3.2), // pulse: 3.2s
                  child: const _Badge(Icons.thermostat_rounded, Color(0xFFEFB8C8), Color(0xFF492532)),
                ),
              ),
              const SizedBox(width: 10),
              Text(t == null ? '--°${f ? 'F' : 'C'}' : fmtTemp(t, f), style: value),
              const SizedBox(width: 32), // design: 10 px gap + 12 px spacer + 10 px gap
              Loop(
                builder: (_, s) => Transform.translate(
                  offset: Offset(0, -3 * wave(s, 3.6)), // bob: 3.6s
                  child: const _Badge(Icons.water_drop_outlined, Color(0xFFD0BCFF), Color(0xFF381E72)),
                ),
              ),
              const SizedBox(width: 10),
              Text(h == null ? '--%' : '${h.round()}%', style: value),
            ],
          ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.icon, this.bg, this.fg);
  final IconData icon;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Icon(icon, size: 18, color: fg),
      );
}
