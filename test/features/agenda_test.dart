import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_clock/features/calendar/calendar_ics.dart';

void main() {
  final ics = File('test/fixtures/agenda_recurring.ics').readAsStringSync();
  // Saturday 2027-03-27 12:00 UTC; the window runs to 2027-04-03 12:00 UTC (DST change on 03-28).
  final now = DateTime.utc(2027, 3, 27, 12);
  final events = nextEvents(ics, now, limit: 50);
  List<String> at(String title) => [
    for (final e in events.where((e) => e.title == title))
      DateTime.fromMillisecondsSinceEpoch(e.startMs, isUtc: true).toIso8601String(),
  ];

  test('weekly TZID rule follows the Berlin DST change', () {
    expect(at('Berlin weekly'), ['2027-03-28T08:00:00.000Z']); // 10:00 CEST, not 09:00Z
  });
  test('EXDATE drops one instance', () {
    expect(at('Standup'), isNot(contains('2027-03-29T08:00:00.000Z')));
    expect(at('Standup'), hasLength(6));
  });
  test('RECURRENCE-ID override replaces the original instance', () {
    expect(at('Gym'), isEmpty);
    expect(at('Gym moved'), ['2027-04-01T09:00:00.000Z']);
  });
  test('all-day event', () {
    final h = events.singleWhere((e) => e.title == 'Holiday');
    expect(h.allDay, isTrue);
    expect(DateTime.fromMillisecondsSinceEpoch(h.startMs), DateTime(2027, 3, 30));
    expect(h.endMs - h.startMs, const Duration(days: 1).inMilliseconds);
  });
  test('COUNT and UNTIL', () {
    expect(at('Course'), hasLength(2));
    expect(at('Ended'), isEmpty);
  });
  test('sorted and limited', () {
    expect(events.map((e) => e.startMs), orderedEquals([...events.map((e) => e.startMs)]..sort()));
    expect(nextEvents(ics, now, limit: 3), hasLength(3));
  });
}
