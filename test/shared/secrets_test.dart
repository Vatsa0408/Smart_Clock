import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_clock/shared/secrets.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('secrets'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('set persists across instances, null removes, no tmp file left', () async {
    await SecretsStore(dir).set('ics_url', 'https://x');
    final s = SecretsStore(dir);
    expect(await s.get<String>('ics_url'), 'https://x');
    expect(await s.has('ics_url'), isTrue);
    await s.set('ics_url', null);
    expect(await SecretsStore(dir).has('ics_url'), isFalse);
    expect(dir.listSync().map((f) => f.path.endsWith('.tmp')), everyElement(isFalse));
  });

  test('corrupt file reads as empty', () async {
    File('${dir.path}${Platform.pathSeparator}secrets.json').writeAsStringSync('{nope');
    expect(await SecretsStore(dir).get<String>('a'), isNull);
  });
}
