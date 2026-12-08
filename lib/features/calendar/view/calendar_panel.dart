import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../../clock/clock_bloc.dart';
import '../calendar_bloc.dart';
import '../calendar_ics.dart';

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// Upcoming events grouped by day (Today / Tomorrow / weekday); the next one is highlighted.
class CalendarPanel extends StatelessWidget {
  const CalendarPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final hour24 = context.select((ClockBloc b) => b.state.hour24);
    final now = context.select((ClockBloc b) => b.state.now);
    final cal = context.watch<CalendarBloc>().state;
    if (!cal.configured) return Center(child: Text('Add a calendar in Settings', style: flex(28, 500, kText)));
    final events = cal.upcoming(now);
    final today = DateTime(now.year, now.month, now.day);
    String? lastLabel;
    return ListView(
      children: [
        if (cal.error && cal.fetchedAt != null)
          Text('Updated ${ageLabel(now.difference(cal.fetchedAt!))}', style: flex(18, 500, kText)),
        if (events.isEmpty) Text('Nothing in the next 7 days', style: flex(28, 500, kText)),
        for (final (i, e) in events.indexed) ...[
          () {
            final start = DateTime.fromMillisecondsSinceEpoch(e.startMs);
            final days = DateTime(start.year, start.month, start.day).difference(today).inDays;
            final label = days <= 0 ? 'Today' : days == 1 ? 'Tomorrow' : _weekdays[start.weekday - 1];
            if (label == lastLabel) return const SizedBox.shrink();
            lastLabel = label;
            return Padding(padding: const EdgeInsets.only(bottom: 10), child: SectionLabel(label, top: 6));
          }(),
          _Row(e, hour24: hour24, next: i == 0),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.e, {required this.hour24, required this.next});
  final AgendaEvent e;
  final bool hour24, next;

  @override
  Widget build(BuildContext context) {
    final fg = next ? const Color(0xFFEADDFF) : kText;
    final start = DateTime.fromMillisecondsSinceEpoch(e.startMs);
    return Container(
      height: 68,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.only(left: 12, right: 28),
      decoration: BoxDecoration(color: next ? const Color(0xFF4F378B) : kSurfaceHi, borderRadius: BorderRadius.circular(34)),
      child: Row(
        children: [
          Container(
            width: 128,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: next ? kPrimary : kSecondary, borderRadius: BorderRadius.circular(23)),
            child: Text(e.allDay ? 'All day' : hm(start.hour, start.minute, hour24), style: flex(24, 600, next ? kOnPrimary : kOnSecondary, tabular: true)),
          ),
          const SizedBox(width: 24),
          Expanded(child: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: flex(28, 500, fg))),
          if (next) Text('NEXT', style: flex(18, 700, fg, em: .04)),
        ],
      ),
    );
  }
}
