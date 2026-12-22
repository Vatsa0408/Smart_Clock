import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:bonsoir/bonsoir.dart';
import 'package:equatable/equatable.dart';

import '../speaker/cast_frame.dart';

const _conn = 'urn:x-cast:com.google.cast.tp.connection';
const _recv = 'urn:x-cast:com.google.cast.receiver';

final class CastDevice extends Equatable {
  const CastDevice(this.name, this.model, this.host, {this.volume, this.muted = false});
  final String name, model, host;

  /// null = device did not report a volume (not controllable).
  final double? volume;
  final bool muted;

  CastDevice copyWith({double? volume, bool? muted}) =>
      CastDevice(name, model, host, volume: volume ?? this.volume, muted: muted ?? this.muted);

  @override
  List<Object?> get props => [name, model, host, volume, muted];
}

/// Every Google Cast device on the LAN (Nest/Home speakers, displays, Chromecasts, Cast TVs) via mDNS.
/// Smart plugs are not Cast devices: they use the Tuya LAN protocol (see features/smart_plug). Lights/thermostats are not covered.
class CastDevicesStore {
  Future<List<CastDevice>> scan({Duration window = const Duration(seconds: 6)}) async {
    final d = BonsoirDiscovery(type: '_googlecast._tcp');
    await d.initialize();
    final found = <String, CastDevice>{};
    final sub = d.eventStream!.listen((e) {
      if (e is BonsoirDiscoveryServiceFoundEvent) e.service.resolve(d.serviceResolver);
      if (e is BonsoirDiscoveryServiceResolvedEvent) {
        final a = e.service.attributes; // TXT: fn, md, id
        final ip = e.service.hostAddresses.firstWhere((h) => !h.contains(':'), orElse: () => '');
        if (ip.isNotEmpty) found[a['id'] ?? ip] = CastDevice(a['fn'] ?? e.service.name, a['md'] ?? 'Cast device', ip);
      }
    });
    try {
      await d.start();
      await Future<void>.delayed(window);
    } finally {
      await sub.cancel();
      await d.stop();
    }
    final list = await Future.wait([
      for (final d in found.values)
        control(d.host).then((r) => r == null ? d : d.copyWith(volume: r.volume, muted: r.muted)),
    ]);
    return list..sort((a, b) => a.name.compareTo(b.name));
  }

  /// One short Cast session: optionally set [volume]/[muted], return the volume the device reports (null = unreachable).
  /// ponytail: connection per command (~100 ms on LAN); keep sockets open if sliders feel laggy.
  Future<({double volume, bool muted})?> control(String host, {double? volume, bool? muted}) async {
    SecureSocket? s;
    try {
      s = await SecureSocket.connect(host, 8009,
          onBadCertificate: (_) => true, timeout: const Duration(seconds: 3)); // self-signed device certs, LAN only
      final done = Completer<({double volume, bool muted})?>();
      var buf = <int>[], req = 0;
      void send(String ns, Map<String, Object?> m) {
        if (ns != _conn) m['requestId'] = ++req;
        s!.add(encodeCastFrame('sender-0', 'receiver-0', ns, m));
      }

      s.listen((d) {
        buf.addAll(d);
        while (buf.length >= 4 && !done.isCompleted) {
          final len = ByteData.sublistView(Uint8List.fromList(buf.sublist(0, 4))).getUint32(0);
          if (buf.length < 4 + len) return;
          final msg = decodeCastMessage(Uint8List.fromList(buf.sublist(4, 4 + len)));
          buf = buf.sublist(4 + len);
          final v = (msg?.$2['status'] as Map?)?['volume'] as Map?;
          if (msg?.$2['type'] == 'RECEIVER_STATUS' && v?['level'] != null) {
            done.complete((volume: (v!['level'] as num).toDouble(), muted: v['muted'] == true));
          }
        }
      }, onError: (_) => done.isCompleted ? null : done.complete(null), onDone: () => done.isCompleted ? null : done.complete(null));
      send(_conn, {'type': 'CONNECT'});
      if (volume == null && muted == null) {
        send(_recv, {'type': 'GET_STATUS'});
      } else {
        send(_recv, {'type': 'SET_VOLUME', 'volume': {'level': ?volume?.clamp(0.0, 1.0), 'muted': ?muted}});
      }
      return await done.future.timeout(const Duration(seconds: 3), onTimeout: () => null);
    } catch (_) {
      return null;
    } finally {
      s?.destroy();
    }
  }
}
