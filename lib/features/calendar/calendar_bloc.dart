import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

import '../../shared/backoff.dart';
import 'calendar_ics.dart';
import 'calendar_store.dart';

part 'calendar_event.dart';
part 'calendar_state.dart';

class CalendarBloc extends HydratedBloc<CalendarEvent, CalendarState> {
  CalendarBloc(this._store, {this.retryBase = const Duration(seconds: 30)}) : super(const CalendarState()) {
    on<CalendarRequested>(_onRequested, transformer: restartable()); // a re-run cancels the running fetch
    on<CalendarUrlSaved>((e, emit) async {
      await _store.saveUrl(e.url.trim());
      emit(const CalendarState()); // the old calendar's events must go
      add(const CalendarRequested());
    });
    _refresh = Timer.periodic(const Duration(minutes: 30), (_) => add(const CalendarRequested()));
  }

  final CalendarStore _store;
  final Duration retryBase;
  Timer? _refresh, _retry;
  int _failures = 0;

  Future<void> _onRequested(CalendarRequested e, Emitter<CalendarState> emit) async {
    _retry?.cancel();
    final url = await _store.url();
    if (url == null) return emit(const CalendarState(configured: false));
    try {
      final events = await _store.fetch(url, DateTime.now());
      _failures = 0;
      emit(CalendarState(events: events, fetchedAt: DateTime.now()));
    } catch (err) {
      debugPrint('Calendar refresh failed: ${err.runtimeType}'); // type only: the message may contain the URL
      emit(state.copyWith(error: true)); // keep the last good events
      _retry = Timer(backoff(_failures++, base: retryBase), () {
        if (!isClosed) add(const CalendarRequested());
      });
    }
  }

  @override
  Future<void> close() {
    _refresh?.cancel();
    _retry?.cancel();
    return super.close();
  }

  @override
  String get storagePrefix => 'CalendarBloc';

  @override
  CalendarState? fromJson(Map<String, dynamic> json) {
    try {
      return CalendarState(
        events: [
          for (final e in json['e'] as List)
            (title: e[0] as String, startMs: e[1] as int, endMs: e[2] as int, allDay: e[3] as bool),
        ],
        fetchedAt: DateTime.tryParse(json['at'] as String? ?? ''),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Map<String, dynamic>? toJson(CalendarState state) => state.configured
      ? {
          'e': [for (final e in state.events) [e.title, e.startMs, e.endMs, e.allDay]],
          'at': state.fetchedAt?.toIso8601String(),
        }
      : null;
}
