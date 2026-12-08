import 'dart:async';

import 'package:bonsoir/bonsoir.dart';
import 'package:equatable/equatable.dart';

final class CastDevice extends Equatable {
  const CastDevice(this.name, this.model, this.host);
  final String name, model, host;

  @override
  List<Object?> get props => [name, model, host];
}

/// Every Google Cast device on the LAN (Nest/Home speakers, displays, Chromecasts, Cast TVs) via mDNS.
/// ponytail: lights/plugs/thermostats live behind the cloud Home Graph API (OAuth), not discoverable locally.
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
    return found.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }
}
