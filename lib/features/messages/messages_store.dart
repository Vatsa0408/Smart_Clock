import 'dart:convert';
import 'dart:io';

import '../../shared/secrets.dart';

typedef NtfyMessage = ({String id, String? title, String body, int priority, int timeS});

/// ntfy server/topic URL and token live in [SecretsStore] only (the URL may contain the secret topic).
class MessagesStore {
  const MessagesStore(this._secrets);
  final SecretsStore _secrets;

  Future<({Uri url, String? token})?> config() async {
    final u = await _secrets.get<String>('ntfy_url'); // e.g. https://ntfy.sh/<long-random-topic>
    final uri = u == null ? null : Uri.tryParse(u);
    return uri == null ? null : (url: uri, token: await _secrets.get<String>('ntfy_token'));
  }

  /// Empty/null url removes the config.
  Future<void> saveConfig(String? url, String? token) async {
    final off = url == null || url.isEmpty;
    await _secrets.set('ntfy_url', off ? null : url);
    await _secrets.set('ntfy_token', off || token == null || token.isEmpty ? null : token);
  }

  /// Streams messages until the connection drops; throws on silence > 2 min (ntfy sends keepalives).
  Stream<NtfyMessage> watch(Uri topic, {String? token, required String since}) async* {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await http.getUrl(
        topic.replace(path: '${topic.path}/json', queryParameters: {...topic.queryParameters, 'since': since}),
      );
      if (token != null && token.isNotEmpty) req.headers.set('Authorization', 'Bearer $token');
      final res = await req.close();
      if (res.statusCode != 200) throw HttpException('ntfy ${res.statusCode}'); // not the URI: it is the secret
      final lines = res
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(minutes: 2)); // ponytail: keepalive default not verified; 2 min is generous
      await for (final line in lines) {
        final m = parseNtfyLine(line);
        if (m != null) yield m;
      }
    } finally {
      http.close(force: true);
    }
  }
}

/// Pure: null for open / keepalive / blank lines.
NtfyMessage? parseNtfyLine(String line) {
  if (line.trim().isEmpty) return null;
  final j = jsonDecode(line) as Map<String, dynamic>;
  if (j['event'] != 'message') return null;
  return (
    id: j['id'] as String,
    title: j['title'] as String?,
    body: j['message'] as String? ?? '',
    priority: (j['priority'] as num?)?.toInt() ?? 3,
    timeS: (j['time'] as num).toInt(),
  );
}
