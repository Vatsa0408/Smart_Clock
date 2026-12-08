import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../timers_bloc.dart';

/// Top-of-screen "Tea · done" pills for every ringing timer, above all pages.
class TimersBanner extends StatelessWidget {
  const TimersBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final ringing = context.select((TimersBloc b) => [for (final t in b.state.timers) if (b.state.ringing.contains(t.id)) t]);
    if (ringing.isEmpty) return const SizedBox.shrink();
    return Positioned(
      top: 16,
      left: 0,
      right: 0,
      child: Column(
        spacing: 10,
        children: [
          for (final t in ringing)
            Container(
              padding: const EdgeInsets.fromLTRB(32, 12, 16, 12),
              decoration: BoxDecoration(color: const Color(0xFF633B48), borderRadius: BorderRadius.circular(60)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 20,
                children: [
                  const Icon(Icons.alarm, size: 40, color: Color(0xFFEFB8C8)),
                  Text('${t.label} · done', style: flex(36, 600, Colors.white)),
                  Btn(
                    onTap: () => context.read<TimersBloc>().add(TimerRemoved(t.id)),
                    bg: kPrimary,
                    fg: kOnPrimary,
                    size: 26,
                    height: 64,
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: const Text('Dismiss'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
