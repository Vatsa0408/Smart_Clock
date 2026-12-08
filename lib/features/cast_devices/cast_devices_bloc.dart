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
  }

  final CastDevicesStore _store;
}
