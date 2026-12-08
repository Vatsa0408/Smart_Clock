import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'cast_devices_store.dart';

export 'cast_devices_store.dart' show CastDevice;

part 'cast_devices_event.dart';
part 'cast_devices_state.dart';

class CastDevicesBloc extends Bloc<CastDevicesEvent, CastDevicesState> {
  CastDevicesBloc(this._store) : super(const CastDevicesState()) {
    on<CastDevicesScanned>((e, emit) async {
      emit(CastDevicesState(devices: state.devices, scanning: true));
      try {
        emit(CastDevicesState(devices: await _store.scan()));
      } catch (err) {
        debugPrint('Cast scan failed: $err'); // -> diagnostics log
        emit(CastDevicesState(devices: state.devices));
      }
    }, transformer: (events, mapper) => events.where((_) => !state.scanning).asyncExpand(mapper));
    on<CastVolumeSet>((e, emit) {
      _update(emit, e.host, (d) => d.copyWith(volume: e.level)); // optimistic
      _store.control(e.host, volume: e.level);
    });
    on<CastMuteToggled>((e, emit) {
      final d = state.devices.firstWhere((d) => d.host == e.host);
      _update(emit, e.host, (d) => d.copyWith(muted: !d.muted));
      _store.control(e.host, muted: !d.muted);
    });
  }

  void _update(Emitter<CastDevicesState> emit, String host, CastDevice Function(CastDevice) f) => emit(
      CastDevicesState(devices: [for (final d in state.devices) d.host == host ? f(d) : d], scanning: state.scanning));

  final CastDevicesStore _store;
}
