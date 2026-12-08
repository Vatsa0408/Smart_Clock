part of 'calendar_bloc.dart';

final class CalendarState extends Equatable {
  const CalendarState({this.events = const [], this.fetchedAt, this.error = false, this.configured = true});
  final List<AgendaEvent> events;
  final DateTime? fetchedAt;
  final bool error, configured;

  /// Events that have not ended yet: the cached list ages correctly offline.
  List<AgendaEvent> upcoming(DateTime now) =>
      events.where((e) => e.endMs >= now.millisecondsSinceEpoch).toList();

  CalendarState copyWith({bool? error}) =>
      CalendarState(events: events, fetchedAt: fetchedAt, error: error ?? this.error, configured: configured);

  @override
  List<Object?> get props => [events, fetchedAt, error, configured];
}
