import 'dart:convert';
import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pointycastle/export.dart' show MD5Digest;
import 'package:smart_clock/features/smart_plug/smart_plug_bloc.dart';
import 'package:smart_clock/features/smart_plug/smart_plug_store.dart';
import 'package:smart_clock/features/smart_plug/tuya_protocol.dart';

class _Store extends Mock implements TuyaPlugStore {}

const _k = '0123456789abcdef';
const _a = (id: 'a', name: 'Lamp', key: _k, ip: '10.0.0.2', version: '3.3');
const _b = (id: 'b', name: 'Desk', key: _k, ip: '10.0.0.3', version: '3.3');
const _on = (on: true, watts: 12.3);

void main() {
  setUpAll(() => registerFallbackValue(_a));

  test('parsePlugConfigs accepts tinytuya devices.json and rejects bad entries', () {
    final c = parsePlugConfigs('[{"name":"LED lights","id":"bf01","key":"$_k","ver":"3.4"}]');
    expect(c.single, (id: 'bf01', name: 'LED lights', key: _k, ip: null, version: '3.4'));
    expect(() => parsePlugConfigs('[{"name":"x","id":"a"}]'), throwsFormatException);
    expect(() => parsePlugConfigs('[{"name":"x","id":"a","key":"short"}]'), throwsFormatException);
    expect(() => parsePlugConfigs('{}'), throwsFormatException);
  });

  test('parseDps: switch + 0.1 W scale', () {
    expect(parseDps({'1': true, '19': 123}), _on);
    expect(parseDps({'1': false}), (on: false, watts: null));
  });

  group('protocol', () {
    test('crc32 matches the standard check value', () => expect(crc32(utf8.encode('123456789')), 0xCBF43926));

    test('frame round-trip (DP_QUERY and CONTROL with version header)', () {
      for (final cmd in [tuyaDpQuery, tuyaControl]) {
        final json = '{"dps":{"1":true},"cmd":$cmd}';
        final f = tuyaDecode(tuyaEncode(5, cmd, Uint8List.fromList(utf8.encode(json)), _k), _k);
        expect((f.seq, f.cmd, f.retcode, utf8.decode(f.data)), (5, cmd, 0, json));
      }
    });

    test('rejects corrupted CRC and wrong key', () {
      final frame = tuyaEncode(1, tuyaDpQuery, Uint8List.fromList(utf8.encode('{}')), _k);
      final bad = Uint8List.fromList(frame)..[17] ^= 1;
      expect(() => tuyaDecode(bad, _k), throwsFormatException);
      expect(() => tuyaDecode(frame, 'fedcba9876543210'), throwsA(anything));
    });

    test('decodes a device reply with retcode', () {
      final enc = tuyaAes(Uint8List.fromList(utf8.encode(_k)), Uint8List.fromList(utf8.encode('{"dps":{"1":true}}')), encrypt: true);
      final body = [0, 0, 0, 0, ...enc];
      final head = (ByteData(16)
            ..setUint32(0, 0x55AA)
            ..setUint32(4, 1)
            ..setUint32(8, tuyaDpQuery)
            ..setUint32(12, body.length + 8))
          .buffer
          .asUint8List();
      final tail = (ByteData(8)
            ..setUint32(0, crc32([...head, ...body]))
            ..setUint32(4, 0xAA55))
          .buffer
          .asUint8List();
      expect(utf8.decode(tuyaDecode(Uint8List.fromList([...head, ...body, ...tail]), _k).data), '{"dps":{"1":true}}');
    });

    test('parseBeacon: plain (6666) and AES (6667)', () {
      const j = '{"ip":"10.0.0.9","gwId":"bf01","version":"3.3"}';
      Uint8List wrap(List<int> p) => Uint8List.fromList([...List.filled(20, 0), ...p, ...List.filled(8, 0)]);
      expect(parseBeacon(wrap(utf8.encode(j))), (ip: '10.0.0.9', id: 'bf01', version: '3.3'));
      final key = MD5Digest().process(Uint8List.fromList(utf8.encode('yGAdlopoPVldABfn')));
      final enc = tuyaAes(key, Uint8List.fromList(utf8.encode(j)), encrypt: true);
      expect(parseBeacon(wrap(enc)), (ip: '10.0.0.9', id: 'bf01', version: '3.3'));
      expect(parseBeacon(Uint8List(5)), isNull);
    });
  });

  group('SmartPlugBloc', () {
    late _Store store;
    setUp(() => store = _Store());
    SmartPlugBloc build() => SmartPlugBloc(store, poll: const Duration(hours: 1));

    blocTest<SmartPlugBloc, SmartPlugState>(
      'no configs: empty state, status never called',
      build: () {
        when(store.configs).thenAnswer((_) async => const []);
        return build();
      },
      act: (b) => b.add(const SmartPlugStarted()),
      expect: () => [const SmartPlugState()],
      verify: (_) => verifyNever(() => store.status(any())),
    );

    blocTest<SmartPlugBloc, SmartPlugState>(
      'refresh: one online with W, one offline',
      build: () {
        when(store.configs).thenAnswer((_) async => [_a, _b]);
        when(() => store.status(_a)).thenAnswer((_) async => _on);
        when(() => store.status(_b)).thenAnswer((_) async => throw StateError('x'));
        return build();
      },
      act: (b) => b.add(const SmartPlugStarted()),
      wait: const Duration(milliseconds: 50),
      verify: (b) {
        expect(b.state.plugs, const [Plug('a', 'Lamp', watts: 12.3, on: true), Plug('b', 'Desk', online: false)]);
        expect(b.state.toString(), isNot(contains(_k)));
      },
    );

    blocTest<SmartPlugBloc, SmartPlugState>(
      'switch: optimistic, then reverted with error when setOn throws',
      build: () {
        when(store.configs).thenAnswer((_) async => [_a]);
        when(() => store.status(_a)).thenAnswer((_) async => (on: false, watts: null));
        when(() => store.setOn(_a, true)).thenAnswer((_) async => throw StateError('x'));
        return build();
      },
      act: (b) async {
        b.add(const SmartPlugStarted());
        await Future<void>.delayed(const Duration(milliseconds: 50));
        b.add(const SmartPlugSwitched('a', true));
      },
      wait: const Duration(milliseconds: 50),
      verify: (b) {
        expect(b.state.plugs.single.on, isFalse);
        expect(b.state.error, 'Could not switch Lamp');
      },
    );

    blocTest<SmartPlugBloc, SmartPlugState>(
      'two quick switches on one id call setOn once',
      build: () {
        when(store.configs).thenAnswer((_) async => [_a]);
        when(() => store.status(_a)).thenAnswer((_) async => (on: false, watts: null));
        when(() => store.setOn(any(), any())).thenAnswer((_) => Future.delayed(const Duration(milliseconds: 30)));
        return build();
      },
      act: (b) async {
        b.add(const SmartPlugStarted());
        await Future<void>.delayed(const Duration(milliseconds: 50));
        b
          ..add(const SmartPlugSwitched('a', true))
          ..add(const SmartPlugSwitched('a', true));
      },
      wait: const Duration(milliseconds: 100),
      verify: (_) => verify(() => store.setOn(_a, true)).called(1),
    );

    blocTest<SmartPlugBloc, SmartPlugState>(
      'three failed refreshes trigger one scan that saves the new IP',
      build: () {
        when(store.configs).thenAnswer((_) async => [_a]);
        when(() => store.status(any())).thenAnswer((_) async => throw StateError('x'));
        when(store.scan).thenAnswer((_) async => {'a': (ip: '10.0.0.77', version: '3.3')});
        when(() => store.saveConfigs(any())).thenAnswer((_) async {});
        return build();
      },
      act: (b) async {
        b.add(const SmartPlugStarted()); // miss 1
        for (var i = 0; i < 2; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          b.add(const SmartPlugRefreshed());
        }
      },
      wait: const Duration(milliseconds: 100),
      verify: (_) {
        verify(store.scan).called(1);
        final saved = verify(() => store.saveConfigs(captureAny())).captured.single as List<PlugConfig>;
        expect(saved.single.ip, '10.0.0.77');
      },
    );

    blocTest<SmartPlugBloc, SmartPlugState>(
      'ConfigSaved: bad json sets error; good json merges by id',
      build: () {
        when(store.configs).thenAnswer((_) async => [_a]);
        when(() => store.status(any())).thenAnswer((_) async => _on);
        when(store.scan).thenAnswer((_) async => {});
        when(() => store.saveConfigs(any())).thenAnswer((_) async {});
        return build();
      },
      act: (b) async {
        b.add(const SmartPlugStarted());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        b.add(const SmartPlugConfigSaved('bad'));
        await Future<void>.delayed(const Duration(milliseconds: 30));
        b.add(SmartPlugConfigSaved('[{"id":"b","name":"Desk","key":"$_k"}]'));
      },
      wait: const Duration(milliseconds: 100),
      verify: (_) {
        final saved = verify(() => store.saveConfigs(captureAny())).captured.first as List<PlugConfig>;
        expect(saved.map((c) => c.id), ['a', 'b']);
      },
    );
  });
}
