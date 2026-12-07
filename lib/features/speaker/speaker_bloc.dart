import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

import '../../shared/backoff.dart';
import 'speaker_store.dart';

export 'speaker_store.dart' show SpeakerStatus;

part 'speaker_event.dart';
part 'speaker_state.dart';

class SpeakerBloc extends HydratedBloc<SpeakerEvent, SpeakerState> {
  SpeakerBloc(this._store, {this.retryBase = const Duration(seconds: 30)}) : super(const SpeakerState()) {
    on<SpeakerStarted>(_onStarted);
    on<SpeakerHostSet>((e, emit) {
      final host = e.host.trim();
      emit(SpeakerState(host: host.isEmpty ? null : host, name: host.isEmpty ? null : host));
      add(const SpeakerStarted());
    });
    on<_SpeakerStatusReceived>((e, emit) {
      _failures = 0;
      emit(state.copyWith(connection: SpeakerConnection.connected, status: e.status));
    });
    on<_SpeakerLost>((e, emit) {
      debugPrint('Speaker lost: ${e.reason}'); // -> diagnostics log
      emit(state.copyWith(connection: SpeakerConnection.offline));
      _retry?.cancel();
      _retry = Timer(backoff(_failures++, base: retryBase), () {
        if (!isClosed) add(const SpeakerStarted());
      });
    });
    on<SpeakerVolumeSet>((e, emit) {
      emit(state.copyWith(status: state.status.copyWith(volume: e.level))); // optimistic; device echoes
      _store.setVolume(e.level);
    });
    on<SpeakerMuteToggled>((e, _) => _store.setMuted(!state.status.muted));
    on<SpeakerPlayPausePressed>((e, _) => state.status.playing ? _store.pause() : _store.play());
    on<SpeakerStopPressed>((e, _) => _store.stopApp());
    _sub = _store.status.listen((s) => add(_SpeakerStatusReceived(s)), onError: (Object e) => add(_SpeakerLost(e)));
  }

  final SpeakerStore _store;
  final Duration retryBase;
  late final StreamSubscription<SpeakerStatus> _sub;
  Timer? _retry;
  int _failures = 0;

  Future<void> _onStarted(SpeakerStarted e, Emitter<SpeakerState> emit) async {
    _retry?.cancel();
    emit(state.copyWith(connection: SpeakerConnection.searching));
    try {
      var host = state.host;
      if (host == null) {
        final found = await _store.discover();
        if (found == null) {
          add(const _SpeakerLost('no speaker found'));
          return;
        }
        host = found.host;
        emit(state.copyWith(host: found.host, name: found.name));
      }
      await _store.connect(host);
    } catch (err) {
      add(_SpeakerLost(err));
    }
  }

  @override
  Future<void> close() {
    _retry?.cancel();
    _sub.cancel();
    _store.disconnect();
    return super.close();
  }

  // Fixed so persisted state survives obfuscated release builds.
  @override
  String get storagePrefix => 'SpeakerBloc';

  @override
  SpeakerState? fromJson(Map<String, dynamic> json) =>
      SpeakerState(host: json['host'] as String?, name: json['name'] as String?);

  @override
  Map<String, dynamic>? toJson(SpeakerState state) => {'host': state.host, 'name': state.name};
}
