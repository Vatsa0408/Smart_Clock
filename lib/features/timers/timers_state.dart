part of 'timers_bloc.dart';

final class TimerItem extends Equatable {
  const TimerItem({required this.id, required this.label, required this.total, required this.endsAtMs});
  final int id, total, endsAtMs; // total in seconds, endsAtMs = epoch ms
  final String label;

  int leftSec(DateTime now) => ((endsAtMs - now.millisecondsSinceEpoch) / 1000).ceil().clamp(0, total);

  @override
  List<Object> get props => [id, label, total, endsAtMs];
}

final class TimersState extends Equatable {
  const TimersState({
    this.timers = const [],
    this.ringing = const {},
    this.seq = 1,
    this.stopwatchTab = false,
    this.swRunning = false,
    this.swSec = 0,
  });

  static const maxTimers = 3;

  final List<TimerItem> timers;

  /// Ids at or past their end that are not dismissed yet. Recomputed by the first tick after a restart.
  final Set<int> ringing;
  final int seq;
  final bool stopwatchTab, swRunning;
  final int swSec;

  /// Timer shown as a chip on the clock card: first running, else first ringing.
  TimerItem? get chip =>
      timers.where((t) => !ringing.contains(t.id)).firstOrNull ?? timers.firstOrNull;

  TimersState copyWith({List<TimerItem>? timers, Set<int>? ringing, int? seq, bool? stopwatchTab, bool? swRunning, int? swSec}) =>
      TimersState(
        timers: timers ?? this.timers,
        ringing: ringing ?? this.ringing,
        seq: seq ?? this.seq,
        stopwatchTab: stopwatchTab ?? this.stopwatchTab,
        swRunning: swRunning ?? this.swRunning,
        swSec: swSec ?? this.swSec,
      );

  @override
  List<Object> get props => [timers, ringing, seq, stopwatchTab, swRunning, swSec];
}
