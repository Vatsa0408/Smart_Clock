import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:hydrated_bloc/hydrated_bloc.dart';

import '../clock/clock_bloc.dart' show isKnownZone;
import 'config_form.dart';
import 'settings_store.dart';

part 'settings_event.dart';
part 'settings_state.dart';

class SettingsBloc extends HydratedBloc<SettingsEvent, SettingsState> {
  SettingsBloc(this._store) : super(const SettingsState()) {
    on<SettingsNightScheduleChanged>(
      (e, emit) => emit(
        state.copyWith(
          nightStartMin: e.startMin,
          nightEndMin: e.endMin,
          nightBrightness: e.brightness?.clamp(0.02, 0.5),
        ),
      ),
    );
    on<SettingsLowBatteryChanged>(
      (e, emit) => emit(state.copyWith(lowBatteryPct: e.pct.clamp(5, 50))),
    );
    on<SettingsOverheatChanged>(
      (e, emit) => emit(state.copyWith(overheatC: e.c.clamp(38.0, 55.0))),
    );
    on<SettingsBurnInToggled>((e, emit) => emit(state.copyWith(burnInOrbit: e.on)));
    on<SettingsNightAutoToggled>((e, emit) => emit(state.copyWith(nightAuto: e.on)));
    on<SettingsKeepProtectToggled>((e, emit) => emit(state.copyWith(keepProtect: e.on)));
    on<SettingsAmbientToggled>((e, emit) => emit(state.copyWith(ambient: e.on)));
    on<SettingsHomePlaceSet>(
      (e, emit) => emit(
        state.copyWith(homeLat: e.place.lat, homeLon: e.place.lon, homeLabel: e.place.label),
      ),
    );
    on<SettingsWorldPlaceSet>((e, emit) {
      final zone = e.place.zone;
      if (zone == null || !isKnownZone(zone)) return; // the picker says "no time zone for this place"
      emit(
        state.copyWith(
          worldLat: e.place.lat,
          worldLon: e.place.lon,
          worldLabel: e.place.label,
          worldZone: zone,
        ),
      );
    });
    on<SettingsSensorOffsetSet>(
      (e, emit) => emit(
        state.copyWith(
          sensorOffsets: {
            ...state.sensorOffsets,
            e.room: (
              (e.dT.clamp(-3.0, 3.0) * 10).round() / 10,
              e.dH.clamp(-10.0, 10.0).roundToDouble(),
            ),
          },
        ),
      ),
    );
    on<SettingsFahrenheitToggled>((e, emit) => emit(state.copyWith(fahrenheit: e.on)));
    on<SettingsHomeAppPickerOpened>((e, _) => _store.openHomeSettings());
    on<SettingsAndroidSettingsOpened>((e, _) => _store.openAndroidSettings());
    on<SettingsPhoneConfigStarted>(_onPhoneStarted);
    on<_SettingsPhoneConfigApplied>((e, emit) {
      emit(state.copyWith(configRevision: state.configRevision + 1, appliedKeys: e.keys));
      add(const SettingsPhoneConfigStopped()); // one-time: the token dies with the server
    });
    on<SettingsPhoneConfigStopped>((e, emit) async {
      await _stopServer();
      emit(state.copyWith(configUrl: ''));
    });
  }

  final SettingsStore _store;
  HttpServer? _server;
  Timer? _stop;

  Future<void> _onPhoneStarted(SettingsPhoneConfigStarted e, Emitter<SettingsState> emit) async {
    await _stopServer();
    final rnd = Random.secure();
    final token = [for (var i = 0; i < 16; i++) rnd.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
    try {
      final s = await _store.startConfigServer(
        token: token,
        status: _store.secretStatus,
        apply: (f) async {
          final v = validateConfig(f);
          if (v.errors.isNotEmpty) return v.errors;
          await _store.applySecrets(v.secrets);
          if (!isClosed) {
            add(_SettingsPhoneConfigApplied([...v.secrets.keys, if (v.speakerHost != null) 'speaker_host:${v.speakerHost}']));
          }
          return const [];
        },
      );
      _server = s.server;
      _stop = Timer(const Duration(minutes: 5), () {
        if (!isClosed) add(const SettingsPhoneConfigStopped());
      });
      emit(state.copyWith(configUrl: s.url.toString()));
    } catch (err) {
      debugPrint('phone config server failed: ${err.runtimeType}');
    }
  }

  Future<void> _stopServer() async {
    _stop?.cancel();
    final s = _server;
    _server = null;
    await s?.close(force: true);
  }

  @override
  Future<void> close() async {
    await _stopServer();
    return super.close();
  }

  @override
  String get storagePrefix => 'SettingsBloc';

  @override
  SettingsState? fromJson(Map<String, dynamic> json) =>
      SettingsState.fromJson(json);

  @override
  Map<String, dynamic>? toJson(SettingsState state) => state.toJson();
}
