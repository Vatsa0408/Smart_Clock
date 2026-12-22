import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'smart_plug_store.dart';

export 'smart_plug_store.dart' show Plug, PlugConfig, TuyaPlugStore, parsePlugConfigs, configToJson;

part 'smart_plug_event.dart';
part 'smart_plug_state.dart';

class SmartPlugBloc extends Bloc<SmartPlugEvent, SmartPlugState> {
  SmartPlugBloc(this._store, {Duration poll = const Duration(seconds: 20)}) : super(const SmartPlugState()) {
    on<SmartPlugStarted>((e, emit) async {
      try {
        _cfg = await _store.configs();
      } on Object {
        _cfg = const [];
      }
      emit(SmartPlugState(plugs: [for (final c in _cfg) Plug(c.id, c.name, online: false)]));
      if (_cfg.isNotEmpty) add(const SmartPlugRefreshed());
    });
    on<SmartPlugRefreshed>(_onRefresh, transformer: droppable());
    on<SmartPlugSwitched>(_onSwitch);
    on<SmartPlugScanned>(_onScan, transformer: droppable());
    on<SmartPlugConfigSaved>((e, emit) async {
      try {
        final next = parsePlugConfigs(e.json);
        final merged = [..._cfg.where((c) => !next.any((n) => n.id == c.id)), ...next]; // merge by id
        await _store.saveConfigs(merged);
        _cfg = merged;
        add(const SmartPlugStarted());
        add(const SmartPlugScanned()); // devices.json may carry no IPs
      } on FormatException catch (err) {
        emit(state.copyWith(error: () => err.message));
      }
    });
    on<SmartPlugRemoved>((e, emit) async {
      await _store.saveConfigs([..._cfg.where((c) => c.id != e.id)]);
      add(const SmartPlugStarted());
    });
    _timer = Timer.periodic(poll, (_) => add(const SmartPlugRefreshed()));
  }

  final TuyaPlugStore _store;
  late final Timer _timer;
  List<PlugConfig> _cfg = const [];
  final _switching = <String>{};
  var _misses = 0;

  Future<void> _onRefresh(SmartPlugRefreshed e, Emitter<SmartPlugState> emit) async {
    if (_cfg.isEmpty) return;
    emit(state.copyWith(loading: true));
    String? problem;
    final results = await Future.wait([
      for (final c in _cfg)
        _store.status(c).then<({bool on, double? watts})?>((s) => s).catchError((Object err) {
          debugPrint('Tuya status ${c.name}: ${err.runtimeType}'); // never the key
          if (err is UnsupportedError) problem = '${c.name}: ${err.message}';
          return null;
        }),
    ]);
    final plugs = [
      for (final (i, c) in _cfg.indexed)
        if (results[i] case final r?)
          Plug(c.id, c.name, on: r.on, watts: r.watts)
        else
          Plug(c.id, c.name, on: state.plugs.where((p) => p.id == c.id).firstOrNull?.on ?? false, online: false),
    ];
    _misses = plugs.any((p) => !p.online) ? _misses + 1 : 0;
    emit(state.copyWith(plugs: plugs, loading: false, error: () => problem));
    if (_misses == 3) add(const SmartPlugScanned()); // IP probably changed
  }

  Future<void> _onSwitch(SmartPlugSwitched e, Emitter<SmartPlugState> emit) async {
    final c = _cfg.where((c) => c.id == e.id).firstOrNull;
    final before = state.plugs.where((p) => p.id == e.id).firstOrNull;
    if (c == null || before == null || !_switching.add(e.id)) return;
    emit(state.withPlug(e.id, (p) => p.copyWith(on: e.on))); // optimistic
    try {
      await _store.setOn(c, e.on);
      emit(state.withPlug(e.id, (p) => p.copyWith(online: true)).copyWith(error: () => null));
    } on Object catch (err) {
      debugPrint('Tuya switch ${c.name}: ${err.runtimeType}');
      emit(state.withPlug(e.id, (_) => before).copyWith(error: () => 'Could not switch ${c.name}'));
    } finally {
      _switching.remove(e.id);
    }
  }

  Future<void> _onScan(SmartPlugScanned e, Emitter<SmartPlugState> emit) async {
    emit(state.copyWith(scanning: true));
    try {
      final found = await _store.scan();
      final next = [
        for (final c in _cfg)
          if (found[c.id] case final f?) (id: c.id, name: c.name, key: c.key, ip: f.ip, version: f.version) else c,
      ];
      await _store.saveConfigs(next);
      _cfg = next;
      _misses = 0;
      emit(state.copyWith(
        scanning: false,
        error: () => found.isEmpty ? 'No plugs answered the LAN scan (same Wi-Fi? firewall?)' : null,
      ));
      add(const SmartPlugRefreshed());
    } on Object catch (err) {
      debugPrint('Tuya scan: ${err.runtimeType}');
      emit(state.copyWith(scanning: false, error: () => 'LAN scan failed'));
    }
  }

  @override
  Future<void> close() {
    _timer.cancel();
    return super.close();
  }
}
