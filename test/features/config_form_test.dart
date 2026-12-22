import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_clock/features/settings/config_form.dart';
import 'package:smart_clock/features/settings/settings_store.dart';

const _mac = 'a4:c1:38:00:11:22', _key = '0123456789abcdef0123456789abcdef';

void main() {
  test('validateConfig accepts a full valid form', () {
    final v = validateConfig({
      'mac0': _mac, 'key0': _key,
      'ics_url': 'webcal://cal.example/x.ics',
      'ntfy_url': 'https://ntfy.example/t',
      'ntfy_token': 'tk',
      'speaker_host': '192.168.1.5',
      'unknown': 'ignored', 'mac1': '', 'key1': '',
    });
    expect(v.errors, isEmpty);
    expect(v.secrets.keys.toSet(), {'sensors', 'ics_url', 'ntfy_url', 'ntfy_token'});
    expect((v.secrets['sensors'] as Map)['Living Room'], {'mac': _mac.toUpperCase(), 'key': _key});
    expect(v.speakerHost, '192.168.1.5');
  });

  test('rejects bad MAC, short key, http URL, IPv6; all-or-nothing', () {
    for (final bad in [
      {'mac0': 'zz', 'key0': _key},
      {'mac0': _mac, 'key0': _key.substring(1)},
      {'ics_url': 'http://cal.example/x.ics'},
      {'speaker_host': '::1'},
    ]) {
      expect(validateConfig(bad).errors, isNotEmpty, reason: '$bad');
    }
    final v = validateConfig({'ntfy_token': 'tk', 'ics_url': 'http://x.example'});
    expect(v.secrets, isEmpty);
  });

  test('tuya_plugs: valid list becomes secrets, invalid is an error with no secrets', () {
    final ok = validateConfig({'tuya_plugs': '[{"name":"Lamp","id":"bf01","key":"0123456789abcdef","ip":"10.0.0.2"}]'});
    expect(ok.errors, isEmpty);
    expect((ok.secrets['tuya_plugs'] as List).single, containsPair('id', 'bf01'));
    final bad = validateConfig({'tuya_plugs': '[{"name":"x","id":"a"}]', 'ntfy_token': 'tk'});
    expect(bad.errors.single, startsWith('Smart plugs:'));
    expect(bad.secrets, isEmpty);
  });

  test('tokenOk', () {
    expect(tokenOk('abc', 'abc'), isTrue);
    expect(tokenOk('abc', 'abd'), isFalse);
    expect(tokenOk('ab', 'abc'), isFalse);
  });

  test('config server: 403 without token, form has no secrets, 413, one apply', () async {
    var applied = 0;
    final r = await const SettingsStore().startConfigServer(
      token: 'tok',
      status: () async => {'ntfy_url': true},
      apply: (f) async {
        applied++;
        return const [];
      },
    );
    addTearDown(() => r.server.close(force: true));
    final base = Uri.parse('http://127.0.0.1:${r.server.port}/');
    final c = HttpClient();
    addTearDown(c.close);
    Future<(int, String)> go(String method, Uri u, [String? body]) async {
      final q = await c.openUrl(method, u);
      if (body != null) q.write(body);
      final res = await q.close();
      return (res.statusCode, await utf8.decoder.bind(res).join());
    }

    expect((await go('GET', base)).$1, 403);
    final (code, html) = await go('GET', base.replace(queryParameters: {'t': 'tok'}));
    expect(code, 200);
    expect(html, contains('{"ntfy_url":true}'));
    expect((await go('POST', base.replace(queryParameters: {'t': 'tok'}), 'x' * 70000)).$1, 413);
    expect((await go('GET', base.replace(path: '/x', queryParameters: {'t': 'tok'}))).$1, 404);
    expect((await go('POST', base.replace(queryParameters: {'t': 'tok'}), '{}')).$1, 200);
    expect(applied, 1);
  });
}
