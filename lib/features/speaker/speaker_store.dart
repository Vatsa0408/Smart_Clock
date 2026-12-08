import 'dart:async';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import 'cast_frame.dart';

const _conn = 'urn:x-cast:com.google.cast.tp.connection';
const _hb = 'urn:x-cast:com.google.cast.tp.heartbeat';
const _recv = 'urn:x-cast:com.google.cast.receiver';
const _media = 'urn:x-cast:com.google.cast.media';

final class SpeakerStatus extends Equatable {
  const SpeakerStatus({
    this.volume = 0,
    this.muted = false,
    this.app,
    this.title,
    this.artist,
    this.playing = false,
    this.canPlayPause = false,
  });

  final double volume;
  final bool muted, playing, canPlayPause;
  final String? app, title, artist;

  /// [clearMedia] resets app/title/artist/playing/canPlayPause (receiver went idle).
  SpeakerStatus copyWith({
    double? volume,
    bool? muted,
    String? app,
    String? title,
    String? artist,
    bool? playing,
    bool? canPlayPause,
    bool clearMedia = false,
  }) =>
      SpeakerStatus(
        volume: volume ?? this.volume,
        muted: muted ?? this.muted,
        app: clearMedia ? null : app ?? this.app,
        title: clearMedia ? null : title ?? this.title,
        artist: clearMedia ? null : artist ?? this.artist,
        playing: clearMedia ? false : playing ?? this.playing,
        canPlayPause: clearMedia ? false : canPlayPause ?? this.canPlayPause,
      );

  @override
  List<Object?> get props => [volume, muted, app, title, artist, playing, canPlayPause];
}

/// Nest Mini over the local Cast v2 protocol (mDNS discovery + TLS on 8009). No cloud account.
class SpeakerStore {
  SecureSocket? _s;
  Timer? _ping;
  var _req = 0;
  var _buf = <int>[];
  String? _transportId, _sessionId;
  int? _mediaSessionId;
  var _status = const SpeakerStatus();
  final _out = StreamController<SpeakerStatus>.broadcast();

  Stream<SpeakerStatus> get status => _out.stream;

  /// First `_googlecast._tcp` that is not a speaker group.
  Future<({String host, String name})?> discover() async {
    final d = BonsoirDiscovery(type: '_googlecast._tcp');
    await d.initialize();
    final found = Completer<({String host, String name})?>();
    final sub = d.eventStream!.listen((e) {
      if (e is BonsoirDiscoveryServiceFoundEvent) e.service.resolve(d.serviceResolver);
      if (e is BonsoirDiscoveryServiceResolvedEvent && !found.isCompleted) {
        final a = e.service.attributes; // TXT: fn, md, id
        final ip = e.service.hostAddresses.firstWhere((h) => !h.contains(':'), orElse: () => '');
        if (ip.isNotEmpty && a['md'] != 'Google Cast Group') {
          found.complete((host: ip, name: a['fn'] ?? 'Nest Mini'));
        }
      }
    });
    try {
      await d.start();
      return await found.future.timeout(const Duration(seconds: 8), onTimeout: () => null);
    } finally {
      await sub.cancel();
      await d.stop();
    }
  }

  Future<void> connect(String host) async {
    await disconnect();
    final s = _s = await SecureSocket.connect(
      host,
      8009,
      onBadCertificate: (_) => true, // device certs are self-signed; LAN only, this socket only
      timeout: const Duration(seconds: 5),
    );
    // Only report loss for the current socket; our own disconnect() must not trigger a reconnect loop.
    void lost([Object? e]) {
      if (identical(s, _s)) _out.addError(e ?? const SocketException('cast socket closed'));
    }

    s.listen(_onData, onError: lost, onDone: lost);
    _send('receiver-0', _conn, {'type': 'CONNECT'});
    _send('receiver-0', _recv, {'type': 'GET_STATUS'});
    _ping = Timer.periodic(const Duration(seconds: 5), (_) => _send('receiver-0', _hb, {'type': 'PING'}));
  }

  void setVolume(double v) =>
      _send('receiver-0', _recv, {'type': 'SET_VOLUME', 'volume': {'level': v.clamp(0.0, 1.0)}});
  void setMuted(bool m) => _send('receiver-0', _recv, {'type': 'SET_VOLUME', 'volume': {'muted': m}});
  void play() => _mediaCmd('PLAY');
  void pause() => _mediaCmd('PAUSE');
  void stopApp() {
    if (_sessionId != null) _send('receiver-0', _recv, {'type': 'STOP', 'sessionId': _sessionId});
  }

  void _mediaCmd(String type) {
    if (_transportId == null || _mediaSessionId == null) return;
    _send(_transportId!, _media, {'type': type, 'mediaSessionId': _mediaSessionId});
  }

  void _send(String dest, String ns, Map<String, Object?> m) {
    if (ns != _hb && ns != _conn) m['requestId'] = ++_req;
    _s?.add(encodeCastFrame('sender-0', dest, ns, m));
  }

  void _onData(Uint8List d) {
    _buf.addAll(d); // ponytail: List<int> copy per frame; fine for a few msgs/sec
    while (_buf.length >= 4) {
      final len = ByteData.sublistView(Uint8List.fromList(_buf.sublist(0, 4))).getUint32(0);
      if (_buf.length < 4 + len) return;
      final frame = Uint8List.fromList(_buf.sublist(4, 4 + len));
      _buf = _buf.sublist(4 + len);
      try {
        final msg = decodeCastMessage(frame);
        if (msg != null) _handle(msg.$2);
      } catch (e) {
        debugPrint('Cast frame ignored: $e'); // -> diagnostics log
      }
    }
  }

  void _handle(Map<String, dynamic> j) {
    switch (j['type']) {
      case 'PING':
        _send('receiver-0', _hb, {'type': 'PONG'});
      case 'RECEIVER_STATUS':
        final s = j['status'] as Map<String, dynamic>;
        final vol = s['volume'] as Map<String, dynamic>? ?? const {};
        final app = (s['applications'] as List?)?.cast<Map<String, dynamic>>().firstOrNull;
        _sessionId = app?['sessionId'] as String?;
        final tid = app?['transportId'] as String?;
        final hasMedia = (app?['namespaces'] as List?)?.any((n) => n['name'] == _media) ?? false;
        if (tid != _transportId) {
          _transportId = tid;
          _mediaSessionId = null;
          if (tid != null && hasMedia) {
            _send(tid, _conn, {'type': 'CONNECT'});
            _send(tid, _media, {'type': 'GET_STATUS'});
          }
        }
        _emit(_status.copyWith(
          volume: (vol['level'] as num?)?.toDouble(),
          muted: vol['muted'] as bool?,
          app: app?['displayName'] as String?,
          clearMedia: app == null,
        ));
      case 'MEDIA_STATUS':
        final st = (j['status'] as List).cast<Map<String, dynamic>>().firstOrNull;
        _mediaSessionId = st?['mediaSessionId'] as int? ?? _mediaSessionId;
        final meta = (st?['media'] as Map?)?['metadata'] as Map?; // media is only sent on change
        _emit(_status.copyWith(
          playing: st?['playerState'] == 'PLAYING',
          canPlayPause: _mediaSessionId != null,
          title: meta?['title'] as String?,
          artist: meta?['artist'] as String?,
        ));
    }
  }

  void _emit(SpeakerStatus s) => _out.add(_status = s);

  Future<void> disconnect() async {
    _ping?.cancel();
    final s = _s;
    _s = null; // set before close so the old socket's onDone is ignored
    _buf = [];
    _transportId = _sessionId = null;
    _mediaSessionId = null;
    _status = const SpeakerStatus();
    await s?.close();
  }
}
