import 'package:equatable/equatable.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

import 'timers_store.dart';

part 'timers_event.dart';
part 'timers_state.dart';

/// Kitchen timers (survive restarts: the state keeps `endsAt`, not "remaining") and the stopwatch.
/// Driven by the once-a-second clock ticks main.dart forwards as [TimersTicked].
class TimersBloc extends HydratedBloc<TimersEvent, TimersState> {
  TimersBloc([this._store = const TimersStore(), this.repeat = const Duration(seconds: 15), this.ringFor = const Duration(minutes: 2)])
      : super(const TimersState()) {
    on<TimerAdded>((e, emit) {
      if (state.timers.length >= TimersState.maxTimers) return;
      final end = _store.now().millisecondsSinceEpoch + e.minutes * 60000;
      emit(state.copyWith(
        timers: [...state.timers, TimerItem(id: state.seq, label: e.label ?? '${e.minutes} min', total: e.minutes * 60, endsAtMs: end)],
        seq: state.seq + 1,
      ));
    });
    // Cancels a running timer and dismisses a ringing one.
    on<TimerRemoved>((e, emit) => emit(state.copyWith(
          timers: state.timers.where((t) => t.id != e.id).toList(),
          ringing: {...state.ringing}..remove(e.id),
        )));
    on<TimersTabChanged>((e, emit) => emit(state.copyWith(stopwatchTab: e.stopwatch)));
    on<StopwatchToggled>((e, emit) => emit(state.copyWith(swRunning: !state.swRunning)));
    on<StopwatchReset>((e, emit) => emit(state.copyWith(swRunning: false, swSec: 0)));
    on<TimersTicked>((e, emit) {
      if (!state.swRunning && state.timers.isEmpty) return;
      final now = _store.now().millisecondsSinceEpoch;
      final due = {for (final t in state.timers) if (t.endsAtMs <= now) t.id};
      // Chime for a new arrival, then every `repeat`, but not for timers that ended while the app was dead.
      final loud = state.timers.any((t) => due.contains(t.id) && now - t.endsAtMs < ringFor.inMilliseconds);
      if (loud && (due.difference(state.ringing).isNotEmpty || now - _lastChime >= repeat.inMilliseconds)) {
        _lastChime = now;
        _store.chime();
      }
      final ringing = due.length == state.ringing.length && due.containsAll(state.ringing) ? state.ringing : due;
      if (!state.swRunning && ringing == state.ringing) return;
      emit(state.copyWith(swSec: state.swRunning ? state.swSec + 1 : null, ringing: ringing));
    });
  }

  final TimersStore _store;
  final Duration repeat, ringFor;
  int _lastChime = 0;

  // Fixed so persisted state survives obfuscated release builds.
  @override
  String get storagePrefix => 'TimersBloc';

  @override
  TimersState? fromJson(Map<String, dynamic> json) => TimersState(
        seq: (json['seq'] as num?)?.toInt() ?? 1,
        timers: [
          for (final t in json['t'] as List? ?? const [])
            TimerItem(id: t[0] as int, label: t[1] as String, total: t[2] as int, endsAtMs: t[3] as int),
        ],
      );

  @override
  Map<String, dynamic>? toJson(TimersState state) => {
        'seq': state.seq,
        't': [for (final t in state.timers) [t.id, t.label, t.total, t.endsAtMs]],
      };
}
