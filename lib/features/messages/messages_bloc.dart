import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

import '../../shared/backoff.dart';
import '../../shared/sound.dart';
import 'messages_store.dart';

part 'messages_event.dart';
part 'messages_state.dart';

class MessagesBloc extends HydratedBloc<MessagesEvent, MessagesState> {
  MessagesBloc(this._store, {this.retryBase = const Duration(seconds: 5)}) : super(const MessagesState()) {
    on<MessagesStarted>(_onStarted, transformer: restartable()); // a re-run drops the running stream
    on<MessagesConfigSaved>((e, emit) async {
      await _store.saveConfig(e.url.trim(), e.token?.trim());
      emit(const MessagesState()); // new topic: old messages and lastId do not apply
      add(const MessagesStarted());
    });
    on<MessageDismissed>((e, emit) => emit(state.dismiss(e.id)));
    on<MessagesNightChanged>((e, _) => _night = e.night);
  }

  final MessagesStore _store;
  final Duration retryBase;
  Timer? _retry;
  int _failures = 0;
  bool _night = false;

  Future<void> _onStarted(MessagesStarted e, Emitter<MessagesState> emit) async {
    _retry?.cancel();
    final c = await _store.config();
    if (c == null) return emit(state.copyWith(configured: false, connected: false));
    emit(state.copyWith(configured: true));
    try {
      await emit.forEach<NtfyMessage>(
        _store.watch(c.url, token: c.token, since: state.lastId ?? '12h'),
        onData: (m) {
          _failures = 0;
          final next = state.add(m);
          if (next != state) _maybeChime(m); // a replayed duplicate must not ring again
          return next.copyWith(connected: true);
        },
      );
    } catch (err) {
      debugPrint('ntfy stream ended: ${err.runtimeType}'); // type only: the message may contain the URL
    }
    if (isClosed) return;
    emit(state.copyWith(connected: false));
    _retry = Timer(backoff(_failures++, base: retryBase), () {
      if (!isClosed) add(const MessagesStarted());
    });
  }

  /// Priority 5 always chimes, 4 only in the daytime.
  void _maybeChime(NtfyMessage m) {
    if (m.priority >= 5 || (m.priority == 4 && !_night)) chime('message');
  }

  @override
  Future<void> close() {
    _retry?.cancel();
    return super.close();
  }

  @override
  String get storagePrefix => 'MessagesBloc';

  /// `{'m': [[id, title, body, priority, timeS]], 'last': id, 'u': [unread ids]}`. Never the URL or token.
  @override
  MessagesState? fromJson(Map<String, dynamic> json) {
    try {
      return MessagesState(
        messages: [
          for (final m in json['m'] as List)
            (id: m[0] as String, title: m[1] as String?, body: m[2] as String, priority: m[3] as int, timeS: m[4] as int),
        ],
        lastId: json['last'] as String?,
        unread: (json['u'] as List).cast<String>(),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Map<String, dynamic>? toJson(MessagesState state) => {
    'm': [for (final m in state.messages) [m.id, m.title, m.body, m.priority, m.timeS]],
    'last': state.lastId,
    'u': state.unread,
  };
}
