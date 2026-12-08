import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../../settings/settings_bloc.dart';
import '../weather_bloc.dart';
import '../weather_store.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Material icon for a WMO weather code (shared with the hourly strip).
IconData weatherIcon(int code) => switch (code) {
  0 => Icons.wb_sunny_rounded,
  1 || 2 => Icons.wb_cloudy_outlined,
  3 || 45 || 48 => Icons.cloud_rounded,
  >= 51 && <= 67 || >= 80 && <= 82 => Icons.grain_rounded,
  >= 71 && <= 77 || 85 || 86 => Icons.ac_unit_rounded,
  >= 95 => Icons.thunderstorm_rounded,
  _ => Icons.help_outline_rounded,
};

/// Up to 7 days for the home or [world] city: weekday, condition, high/low, rain chance.
class DailyStrip extends StatelessWidget {
  const DailyStrip({super.key, this.world = false});
  final bool world;

  @override
  Widget build(BuildContext context) {
    final days =
        context.select(
          (WeatherBloc b) => (world ? b.state.world : b.state.local)?.daily,
        ) ??
        const <Day>[];
    final f = context.select((SettingsBloc b) => b.state.fahrenheit);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
      decoration: BoxDecoration(
        color: kSurfaceHi,
        borderRadius: BorderRadius.circular(40),
      ),
      child: days.isEmpty
          ? Center(
              child: Text(
                'Daily forecast unavailable',
                style: flex(22, 500, kMuted),
              ),
            )
          : Row(
              spacing: 6,
              children: [
                for (final d in days.take(7))
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: kSurface,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 4,
                        children: [
                          // at is shifted by the city's UTC offset, so read it as UTC.
                          Text(
                            _weekdays[DateTime.fromMillisecondsSinceEpoch(
                                  d.at * 1000,
                                  isUtc: true,
                                ).weekday -
                                1],
                            style: flex(17, 500, kMuted),
                          ),
                          Icon(weatherIcon(d.code), size: 28, color: kText),
                          Text(
                            wmoLabel(d.code),
                            style: flex(15, 500, kText),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${fmtTemp(d.high.toDouble(), f, digits: 0, unit: false)} / ${fmtTemp(d.low.toDouble(), f, digits: 0, unit: false)}',
                            style: flex(22, 600, Colors.white),
                          ),
                          Text(
                            d.pop > 0 ? '${d.pop}%' : '',
                            style: flex(15, 500, kPrimary),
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
