import 'dart:convert';
import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';

import '../../shared/secrets.dart';
import 'config_form.dart';

typedef Place = ({double lat, double lon, String label, String? zone});

/// Platform escape hatches (Android only) and the place search.
class SettingsStore {
  const SettingsStore([this._secrets]);
  final SecretsStore? _secrets;
  static final _http = HttpClient()..connectionTimeout = const Duration(seconds: 10);

  /// Open-Meteo geocoding (data: GeoNames, credited in the picker). Needs 2+ characters.
  Future<List<Place>> searchPlaces(String q) async {
    if (q.trim().length < 2) return const [];
    final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': q.trim(),
      'count': '8',
      'language': 'en',
      'format': 'json',
    });
    final res = await (await _http.getUrl(uri)).close().timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw HttpException('geocoding ${res.statusCode}', uri: uri);
    return parsePlaces(jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>);
  }

    /// Which secrets exist (booleans only, for the phone form's badges).
  Future<Map<String, bool>> secretStatus() async => {
    for (final k in const ['sensors', 'ics_url', 'ntfy_url', 'ntfy_token', 'tuya_plugs']) k: await _secrets?.has(k) ?? false,
  };

  /// Writes validated secrets; `sensors` is merged with the stored rooms.
  Future<void> applySecrets(Map<String, Object?> secrets) async {
    final s = _secrets;
    if (s == null) return;
    for (final MapEntry(:key, :value) in secrets.entries) {
      await s.set(key, key == 'sensors' ? {...?await s.get<Map<String, dynamic>>('sensors'), ...value as Map} : value);
    }
  }

  /// One-shot LAN web form (see [validateConfig]); [apply] returns errors, [] = done.
  /// Plain HTTP: protected by the one-time token and WPA only.
  Future<({HttpServer server, Uri url})> startConfigServer({
    required String token,
    required Future<Map<String, bool>> Function() status,
    required Future<List<String>> Function(Map<String, dynamic>) apply,
  }) async {
    final s = await HttpServer.bind(InternetAddress.anyIPv4, 8080).catchError((_) => HttpServer.bind(InternetAddress.anyIPv4, 0));
    s.listen((r) async {
      final res = r.response;
      try {
        if (!tokenOk(r.uri.queryParameters['t'] ?? '', token)) {
          res.statusCode = 403;
        } else if (r.method == 'GET' && r.uri.path == '/') {
          res.headers.contentType = ContentType.html;
          res.headers.set('Cache-Control', 'no-store');
          res.write(configFormHtml.replaceFirst('__STATUS__', jsonEncode(await status())));
        } else if (r.method == 'POST' && r.uri.path == '/') {
          if (r.contentLength > 64 * 1024) {
            res.statusCode = 413;
          } else {
            final body = await utf8.decoder.bind(r).join();
            if (body.length > 64 * 1024) {
              res.statusCode = 413;
            } else {
              final errors = await apply(jsonDecode(body) as Map<String, dynamic>);
              res.headers.contentType = ContentType.json;
              res.write(jsonEncode({'ok': errors.isEmpty, 'errors': errors}));
            }
          }
        } else {
          res.statusCode = 404;
        }
      } catch (_) {
        res.statusCode = 400; // nothing logged: bodies are secrets
      } finally {
        await res.close();
      }
    });
    return (server: s, url: Uri(scheme: 'http', host: await _lanIp(), port: s.port, queryParameters: {'t': token}));
  }

  /// First private IPv4 (192.168/10/172.16-31), else the first non-loopback IPv4, else loopback.
  static Future<String> _lanIp() async {
    final ips = [
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) ...i.addresses.map((a) => a.address),
    ];
    return ips.firstWhere(
      (a) => a.startsWith('192.168.') || a.startsWith('10.') || RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(a),
      orElse: () => ips.firstWhere((a) => !a.startsWith('127.') && !a.startsWith('169.254.'), orElse: () => '127.0.0.1'),
    );
  }

  /// Escape hatch while this app is the HOME launcher: opens the default-home picker.
  Future<void> openHomeSettings() => _intent('android.settings.HOME_SETTINGS');
  Future<void> openAndroidSettings() => _intent('android.settings.SETTINGS');

  Future<void> _intent(String action) async {
    if (!Platform.isAndroid) return;
    await AndroidIntent(
          action: action,
          flags: const [0x10000000],
        ) // FLAG_ACTIVITY_NEW_TASK
        .launch()
        .catchError((_) {});
  }
}

List<Place> parsePlaces(Map<String, dynamic> j) => [
      for (final r in (j['results'] as List? ?? const []).cast<Map<String, dynamic>>())
        (
          lat: (r['latitude'] as num).toDouble(),
          lon: (r['longitude'] as num).toDouble(),
          label: '${r['name']} · ${r['country'] ?? r['admin1'] ?? ''}',
          zone: r['timezone'] as String?,
        ),
    ];

/// Constant-time string compare.
bool tokenOk(String a, String b) {
  if (a.length != b.length) return false;
  var d = 0;
  for (var i = 0; i < a.length; i++) {
    d |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return d == 0;
}
