part of 'calendar_bloc.dart';

sealed class CalendarEvent {
  const CalendarEvent();
}

final class CalendarRequested extends CalendarEvent {
  const CalendarRequested();
}

/// Empty url removes the calendar.
final class CalendarUrlSaved extends CalendarEvent {
  const CalendarUrlSaved(this.url);
  final String url;
}
