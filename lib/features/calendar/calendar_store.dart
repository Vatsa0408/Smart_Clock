import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import '../../shared/secrets.dart';
import 'calendar_ics.dart';

/// Fetches the secret iCal URL (kept in [SecretsStore], never logged) and expands it to upcoming events.
class CalendarStore {
  const CalendarStore(this._secrets);
  final SecretsStore _secrets;

  Future<String?> url() => _secrets.get<String>('ics_url');
  Future<void> saveUrl(String? u) => _secrets.set('ics_url', (u == null || u.isEmpty) ? null : u);

  Future<List<AgendaEvent>> fetch(String url, DateTime now) async {
    final uri = Uri.parse(url.replaceFirst(RegExp('^webcal://', caseSensitive: false), 'https://'));
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final res = await (await http.getUrl(uri)).close().timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw HttpException('ics ${res.statusCode}'); // not the URI: it is the secret
      final ics = await res.transform(utf8.decoder).join();
      return await Isolate.run(() => nextEvents(ics, now)); // Google feeds are MBs: parse off the UI isolate
    } finally {
      http.close(force: true);
    }
  }
}
