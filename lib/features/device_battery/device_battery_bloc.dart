import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'device_battery_store.dart';

part 'device_battery_event.dart';
part 'device_battery_state.dart';

/// Low-battery alert with hysteresis: enters at <= [alertPct] unplugged, leaves when plugged or above [alertPct] + 3.
bool lowAlert({required int? level, required bool plugged, required int alertPct, required bool current}) =>
    level != null && !plugged && (level <= alertPct || (current && level <= alertPct + 3));

class DeviceBatteryBloc extends Bloc<DeviceBatteryEvent, DeviceBatteryState> {
  DeviceBatteryBloc(this._store, {DateTime Function()? now, this.careAfter = const Duration(hours: 24)})
      : _now = now ?? DateTime.now,
        super(const DeviceBatteryState()) {
    on<DeviceBatteryRequested>(_onRequested);
    on<DeviceBatteryThresholdsSet>(
        (e, emit) => emit(state.copyWith(lowPct: e.lowPct, overheatC: e.overheatC)));
    on<DeviceBatteryNightChanged>((e, emit) {
      emit(state.copyWith(night: e.night));
      add(const _DeviceBatteryRechecked());
    });
    on<_DeviceBatteryRechecked>((e, emit) {
      if (_last != null) emit(_next(_last!));
    });
    _recheck = Timer.periodic(const Duration(hours: 1), (_) {
      if (!isClosed) add(const _DeviceBatteryRechecked());
    });
  }

  final DeviceBatteryStore _store;
  DateTime? _lastChime;
  final DateTime Function() _now;
  final Duration careAfter;
  Timer? _recheck;
  BatterySample? _last;
  bool _careChimed = false;

  @override
  Future<void> close() {
    _recheck?.cancel();
    return super.close();
  }

  Future<void> _onRequested(DeviceBatteryRequested e, Emitter<DeviceBatteryState> emit) async {
    try {
      final first = await _store.read();
      if (first == null) return; // Windows: the indicator stays hidden
      emit(_next(first, sound: false)); // no chime at startup
    } on PlatformException catch (err) {
      debugPrint('Battery read failed: ${err.message}');
    }
    await emit.forEach<BatterySample>(_store.updates, onData: (s) => _next(s));
  }

  DeviceBatteryState _next(BatterySample s, {bool sound = true}) {
    _last = s;
    final low = lowAlert(level: s.level, plugged: s.plugged, alertPct: state.lowPct, current: state.low);
    final t = s.tempC;
    final hot = s.healthOverheat ||
        (t != null && (t >= state.overheatC || (state.overheat && t > state.overheatC - 2))); // 2 C hysteresis
    final now = DateTime.now();
    // Chime on entry, then every 30 min while still unplugged and low (one chime path for the whole alert).
    if (sound && low && !state.night && (!state.low || now.difference(_lastChime ?? now).inMinutes >= 30)) {
      _lastChime = now;
      _store.playSound('low_battery');
    }
    if (sound && hot && !state.overheat) _store.playSound('overheat'); // not muted at night
    // Battery care: plugged at 95 %+ for over 24 h; 90 % keeps the count (hysteresis).
    final full = s.plugged && (s.level ?? 0) >= 95;
    final keepFull = state.fullSince != null && s.plugged && (s.level ?? 0) >= 90;
    final since = full || keepFull ? (state.fullSince ?? _now()) : null;
    final care = since != null && _now().difference(since) >= careAfter;
    if (!care) _careChimed = false;
    if (sound && care && !_careChimed && !state.night) {
      _careChimed = true; // chimes once, in daytime, even when the alert began at night
      _store.playSound('battery_care');
    }
    return state.copyWith(
      level: s.level,
      isCharging: s.charging,
      plugged: s.plugged,
      currentMa: s.currentMa,
      tempC: t,
      low: low,
      overheat: hot,
      fullSince: since,
      clearFullSince: since == null,
      care: care,
    );
  }
}
