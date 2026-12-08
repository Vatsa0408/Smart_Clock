import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../../clock/clock_bloc.dart';
import '../../settings/settings_bloc.dart';
import '../weather_bloc.dart';
import '../weather_store.dart';
import 'daily_strip.dart' show weatherIcon;

/// The next 6 hours for the home or [world] city: time, condition, temperature, rain chance.
class HourlyStrip extends StatelessWidget {
  const HourlyStrip({super.key, this.world = false});
  final bool world;

  @override
  Widget build(BuildContext context) {
    context.select(
      (ClockBloc b) => b.state.now.minute,
    ); // minute-rate rebuild drops finished hours
    final all =
        context.select(
          (WeatherBloc b) => (world ? b.state.world : b.state.local)?.hourly,
        ) ??
        const <Hour>[];
    final f = context.select((SettingsBloc b) => b.state.fahrenheit);
    final zone = context.select((SettingsBloc b) => b.state.worldZone);
    final t = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final hours = all.where((h) => h.at > t).take(6).toList();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
      decoration: BoxDecoration(
        color: kSurfaceHi,
        borderRadius: BorderRadius.circular(40),
      ),
      child: hours.isEmpty
          ? Center(
              child: Text(
                'Hourly forecast unavailable',
                style: flex(22, 500, kMuted),
              ),
            )
          : Row(
              spacing: 6,
              children: [
                for (final h in hours)
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: kSurface,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: Column(
                        spacing: 4,
                        children: [
                          Text(
                            '${(world ? zoned(DateTime.fromMillisecondsSinceEpoch(h.at * 1000), zone) : DateTime.fromMillisecondsSinceEpoch(h.at * 1000)).hour.toString().padLeft(2, '0')}:00',
                            style: flex(17, 500, kMuted),
                          ),
                          Icon(weatherIcon(h.code), size: 30, color: kText),
                          Text(
                            wmoLabel(h.code),
                            style: flex(16, 500, kText),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            fmtTemp(
                              h.temp.toDouble(),
                              f,
                              digits: 0,
                              unit: false,
                            ),
                            style: flex(30, 600, Colors.white),
                          ),
                          Text(
                            h.pop > 0 ? '${h.pop}%' : '',
                            style: flex(17, 500, kPrimary),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
