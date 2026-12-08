import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

import '../../shared/backoff.dart';
import 'weather_store.dart';

part 'weather_event.dart';
part 'weather_state.dart';

class WeatherBloc extends HydratedBloc<WeatherEvent, WeatherState> {
  WeatherBloc(this._store, {this.retryBase = const Duration(seconds: 30)})
    : super(const WeatherState()) {
    on<WeatherLocationsSet>((e, emit) {
      final loc = [e.homeLat, e.homeLon, e.worldLat, e.worldLon];
      if (listEquals(loc, state.loc)) {
        return; // same as the cache: keep it (startup case)
      }
      emit(
        WeatherState(loc: loc),
      ); // other city: the old numbers would be wrong
      add(const WeatherRequested());
    });
    on<WeatherRequested>((e, emit) async {
      _retry?.cancel();
      final l = state.loc;
      if (l == null) return;
      try {
        final (local, world) = await (
          _store.fetch(l[0], l[1], detail: true),
          _store.fetch(l[2], l[3], detail: true),
        ).wait;
        _failures = 0;
        // A place change during the fetch makes these numbers stale: its own request follows.
        if (!listEquals(l, state.loc)) return;
        emit(
          WeatherState(
            local: local,
            world: world,
            loc: l,
            fetchedAt: DateTime.now(),
          ),
        );
      } catch (err) {
        debugPrint('Weather refresh failed: $err'); // -> diagnostics log
        emit(state.copyWith(error: true)); // keep the last good data
        _retry = Timer(backoff(_failures++, base: retryBase), () {
          if (!isClosed) add(const WeatherRequested());
        });
      }
    });
    _refresh = Timer.periodic(
      const Duration(minutes: 30),
      (_) => add(const WeatherRequested()),
    );
  }

  final WeatherStore _store;
  final Duration retryBase;
  late final Timer _refresh;
  Timer? _retry;
  int _failures = 0;

  @override
  Future<void> close() {
    _refresh.cancel();
    _retry?.cancel();
    return super.close();
  }

  // Fixed so persisted state survives obfuscated release builds.
  @override
  String get storagePrefix => 'WeatherBloc';

  @override
  WeatherState? fromJson(Map<String, dynamic> json) {
    try {
      return WeatherState(
        local: Weather.fromJson(json['local'] as Map<String, dynamic>),
        world: Weather.fromJson(json['world'] as Map<String, dynamic>),
        loc: (json['loc'] as List)
            .cast<num>()
            .map((n) => n.toDouble())
            .toList(),
        fetchedAt: DateTime.tryParse(json['at'] as String? ?? ''),
      );
    } catch (_) {
      return null; // nothing cached yet or schema changed
    }
  }

  @override
  Map<String, dynamic>? toJson(WeatherState state) => switch (state) {
    WeatherState(:final local?, :final world?, :final loc?) => {
      'local': local.toJson(),
      'world': world.toJson(),
      'loc': loc,
      'at': state.fetchedAt?.toIso8601String(),
    },
    _ => null,
  };
}
