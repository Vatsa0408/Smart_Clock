import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../../settings/settings_bloc.dart';
import 'daily_strip.dart';
import 'hourly_strip.dart';

/// Hourly + daily forecast with a home/world city picker (local UI state, defaults to home).
class TodayForecast extends StatefulWidget {
  const TodayForecast({super.key});

  @override
  State<TodayForecast> createState() => _TodayForecastState();
}

class _TodayForecastState extends State<TodayForecast> {
  bool _world = false;

  @override
  Widget build(BuildContext context) {
    final names = context.select(
      (SettingsBloc b) => [b.state.homeLabel, b.state.worldLabel],
    );
    return Column(
      spacing: 12,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: DropdownButton<bool>(
            value: _world,
            underline: const SizedBox.shrink(),
            dropdownColor: kSurfaceHi,
            style: flex(22, 600, kText),
            items: [
              for (final (i, n) in names.indexed)
                DropdownMenuItem(value: i == 1, child: Text(n)),
            ],
            onChanged: (v) => setState(() => _world = v ?? false),
          ),
        ),
        SizedBox(height: 190, child: HourlyStrip(world: _world)),
        Expanded(child: DailyStrip(world: _world)),
      ],
    );
  }
}
