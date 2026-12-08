import 'package:firstfloor_calendar/firstfloor_calendar.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;

typedef AgendaEvent = ({String title, int startMs, int endMs, bool allDay});

CalDateTime _utc(DateTime d) {
  final u = d.toUtc();
  return CalDateTime.utc(u.year, u.month, u.day, u.hour, u.minute, u.second);
}

/// Pure: occurrences from [now] - 1 h to [now] + 7 d, sorted, first [limit].
/// Runs in a background isolate, which has its own (uninitialised) timezone database.
List<AgendaEvent> nextEvents(String ics, DateTime now, {int limit = 10}) {
  tzdata.initializeTimeZones();
  final cal = CalendarParser().parseFromString(ics);
  final occ = cal.events.occurrences(
    start: _utc(now.subtract(const Duration(hours: 1))),
    end: _utc(now.add(const Duration(days: 7))),
  );
  // The package skips RECURRENCE-ID overrides when expanding: drop the replaced instance ourselves
  // (the override VEVENT is its own occurrence). ponytail: a RECURRENCE-ID in another zone than DTSTART is not matched.
  final replaced = {
    for (final e in cal.events)
      if (e.recurrenceId != null) '${e.uid}|${e.recurrenceId}',
  };
  final out = <AgendaEvent>[];
  for (final (:occurrence, :event) in occ) {
    if (event.recurrenceId == null && replaced.contains('${event.uid}|$occurrence')) continue;
    final start = occurrence.native;
    final allDay = occurrence.isDate;
    final d = event.effectiveDuration;
    final len = d == null
        ? (allDay ? const Duration(days: 1) : Duration.zero)
        : Duration(days: d.weeks * 7 + d.days, hours: d.hours, minutes: d.minutes, seconds: d.seconds);
    out.add((
      title: event.summary ?? '',
      startMs: start.millisecondsSinceEpoch,
      endMs: start.add(len).millisecondsSinceEpoch,
      allDay: allDay,
    ));
  }
  out.sort((a, b) => a.startMs.compareTo(b.startMs));
  return out.take(limit).toList();
}
