import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../../settings/settings_bloc.dart';
import '../../cast_devices/view/cast_devices_card.dart';
import '../sensor_bloc.dart';
import '../sensor_store.dart';

/// Home page: one card per room with 24 h min/max, dew point, ventilate hint and a temperature sparkline.
class SensorHistoryPanel extends StatelessWidget {
  const SensorHistoryPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final rooms = context.select((SensorBloc b) => b.state.rooms);
    return Row(
      spacing: 16,
      children: [for (final r in rooms) Expanded(flex: 2, child: _HistoryCard(r)), const Expanded(flex: 3, child: CastDevicesCard())],
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard(this.room);
  final RoomSensor room;

  @override
  Widget build(BuildContext context) {
    final (dT, dH) = context.select((SettingsBloc b) => b.state.offsetFor(room.name));
    final f = context.select((SettingsBloc b) => b.state.fahrenheit);
    final temps = [for (final s in room.history) s.t + dT];
    final hums = [for (final s in room.history) (s.h + dH).clamp(0, 100).toDouble()];
    final t = room.temperature == null ? null : room.temperature! + dT;
    final h = room.humidity == null ? null : (room.humidity! + dH).clamp(0, 100).toDouble();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: kSurfaceHi, borderRadius: BorderRadius.circular(32)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(room.name, style: flex(18, 600, kMuted)),
          const SizedBox(height: 8),
          Text(t == null ? '--' : fmtTemp(t, f), style: flex(36, 600, Colors.white, em: -.02, height: 1, tabular: true)),
          const SizedBox(height: 8),
          if (temps.isNotEmpty)
            Text('min ${fmtTemp(temps.reduce(math.min), f)} · max ${fmtTemp(temps.reduce(math.max), f)}',
                style: flex(15, 500, kMuted)),
          if (t != null && h != null) ...[
            Text('Humidity ${h.round()}% · Dew point ${fmtTemp(dewPoint(t, h), f)}', style: flex(15, 500, kMuted)),
            if (needsVentilation(h))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Chip(
                  avatar: const Icon(Icons.water_drop, size: 18),
                  label: Text('Ventilate', style: flex(18, 600, kText)),
                ),
              ),
          ],
          const Spacer(),
          SizedBox(
            height: 80,
            child: temps.length < 2
                ? Center(child: Text('Collecting...', style: flex(18, 500, kOutline)))
                : CustomPaint(
                    size: Size.infinite,
                    painter: _TwoLinePainter(temps, hums),
                  ),
          ),
          Text('last 24 h', style: flex(15, 500, kOutline)),
        ],
      ),
    );
  }
}

/// Temperature line plus a faint humidity line, each scaled to its own range.
class _TwoLinePainter extends CustomPainter {
  _TwoLinePainter(this.temps, this.hums);
  final List<double> temps, hums;

  @override
  void paint(Canvas c, Size s) {
    Sparkline(hums, const Color(0x55D0BCFF), 2).paint(c, s);
    Sparkline(temps, const Color(0xFFEFB8C8)).paint(c, s);
  }

  @override
  bool shouldRepaint(_TwoLinePainter o) => o.temps != temps || o.hums != hums;
}

class Sparkline extends CustomPainter {
  Sparkline(this.values, this.color, [this.width = 3]);
  final List<double> values;
  final Color color;
  final double width;

  @override
  void paint(Canvas c, Size s) {
    if (values.length < 2) return;
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    final span = (hi - lo).abs() < .5 ? .5 : hi - lo; // flat lines stay mid-height
    final p = Path();
    for (final (i, v) in values.indexed) {
      final o = Offset(s.width * i / (values.length - 1), s.height * (1 - (v - lo) / span));
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    c.drawPath(
      p,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(Sparkline o) => o.values != values || o.color != color;
}
