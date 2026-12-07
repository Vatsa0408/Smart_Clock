import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_clock/features/messages/messages_bloc.dart';
import 'package:smart_clock/features/messages/messages_store.dart';
import 'package:smart_clock/shared/secrets.dart';
import 'package:smart_clock/shared/sound.dart' as sound;

class _MockStorage extends Mock implements Storage {}

class _FakeStore extends Mock implements MessagesStore {}

NtfyMessage _m(String id, {int priority = 3}) => (id: id, title: null, body: 'b$id', priority: priority, timeS: 1);

void main() {
  late _FakeStore store;
  late List<String> chimes;
  final since = <String>[];
  setUpAll(() => registerFallbackValue(Uri()));

  setUp(() {
    final storage = _MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
    store = _FakeStore();
    chimes = [];
    since.clear();
    sound.chime = (t) async => chimes.add(t);
    when(() => store.config()).thenAnswer((_) async => (url: Uri.parse('https://ntfy.example/secret-topic'), token: 'tk_secret'));
  });
  tearDown(() => sound.chime = sound.playSound);

  void stream(List<List<NtfyMessage>> runs) {
    var i = 0;
    when(() => store.watch(any(), token: any(named: 'token'), since: any(named: 'since'))).thenAnswer((inv) {
      since.add(inv.namedArguments[#since] as String);
      return Stream.fromIterable(i < runs.length ? runs[i++] : const []);
    });
  }

  test('parseNtfyLine: open / keepalive / blank are null, messages parse', () {
    final lines = File('test/fixtures/ntfy.ndjson').readAsLinesSync().map(parseNtfyLine).toList();
    expect(lines.take(3), everyElement(isNull));
    expect(lines[3]!.id, 'm1');
    expect(lines[3]!.title, 'Door');
    expect(lines[3]!.priority, 4);
    expect(lines[4]!.priority, 3);
    expect(lines[4]!.title, isNull);
  });

  test('25 messages keep 20, duplicates are ignored, reconnect resumes from lastId', () async {
    stream([
      [for (var i = 0; i < 25; i++) _m('$i'), _m('24')],
      [_m('25')],
    ]);
    final b = MessagesBloc(store, retryBase: const Duration(milliseconds: 10));
    b.add(const MessagesStarted());
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(b.state.messages.length, 20);
    expect(b.state.messages.first.id, '6');
    expect(b.state.lastId, '25');
    expect(since.take(2), ['12h', '24']);
    expect(b.state.messages.where((m) => m.id == '24').length, 1);
    await b.close();
  });

  test('chimes: priority 5 at night, 4 not at night, replay does not ring twice', () async {
    stream([[_m('a', priority: 5), _m('b', priority: 4), _m('b', priority: 4)]]);
    final b = MessagesBloc(store, retryBase: const Duration(hours: 1));
    b.add(const MessagesNightChanged(true));
    b.add(const MessagesStarted());
    await pumpEventQueue();
    expect(chimes, ['message']);
    await b.close();
  });

  test('config saved clears state; no url gives configured: false; hydrated JSON has no secrets', () async {
    stream([[_m('a')]]);
    when(() => store.saveConfig(any(), any())).thenAnswer((_) async {});
    final b = MessagesBloc(store, retryBase: const Duration(hours: 1));
    b.add(const MessagesStarted());
    await pumpEventQueue();
    final json = jsonEncode(b.toJson(b.state));
    expect(json, isNot(contains('ntfy')));
    expect(json, isNot(contains('secret')));
    expect(b.state.messages, isNotEmpty);
    when(() => store.config()).thenAnswer((_) async => null);
    b.add(const MessagesConfigSaved('', null));
    await pumpEventQueue();
    expect(b.state.messages, isEmpty);
    expect(b.state.configured, isFalse);
    await b.close();
  });

  test('store keeps url and token in secrets only', () async {
    final dir = Directory.systemTemp.createTempSync();
    final s = MessagesStore(SecretsStore(dir));
    expect(await s.config(), isNull);
    await s.saveConfig('https://ntfy.example/t', 'tok');
    expect((await s.config())!.token, 'tok');
    await s.saveConfig('', 'tok');
    expect(await s.config(), isNull);
  });
}
