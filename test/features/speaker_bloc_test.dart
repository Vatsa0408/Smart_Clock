import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_clock/features/speaker/speaker_bloc.dart';
import 'package:smart_clock/features/speaker/speaker_store.dart';

class _MockStorage extends Mock implements Storage {}

class _MockStore extends Mock implements SpeakerStore {}

void main() {
  late _MockStore store;
  late StreamController<SpeakerStatus> status;

  setUp(() {
    final storage = _MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
    store = _MockStore();
    status = StreamController<SpeakerStatus>.broadcast();
    when(() => store.status).thenAnswer((_) => status.stream);
    when(() => store.disconnect()).thenAnswer((_) async {});
    when(() => store.connect(any())).thenAnswer((_) async {});
    when(() => store.discover()).thenAnswer((_) async => (host: '10.0.0.5', name: 'Kitchen'));
  });
  tearDown(() => status.close());

  test('storagePrefix is obfuscation-proof and only host/name persist', () {
    final b = SpeakerBloc(store);
    expect(b.storagePrefix, 'SpeakerBloc');
    expect(b.toJson(const SpeakerState(host: 'h', name: 'n', status: SpeakerStatus(volume: .5))), {'host': 'h', 'name': 'n'});
    b.close();
  });

  blocTest<SpeakerBloc, SpeakerState>(
    'discovers, connects and mirrors pushed status',
    build: () => SpeakerBloc(store),
    act: (b) async {
      b.add(const SpeakerStarted());
      await pumpEventQueue();
      status.add(const SpeakerStatus(volume: .4));
    },
    verify: (b) {
      verify(() => store.connect('10.0.0.5')).called(1);
      expect(b.state.connection, SpeakerConnection.connected);
      expect(b.state.name, 'Kitchen');
      expect(b.state.status.volume, .4);
    },
  );

  blocTest<SpeakerBloc, SpeakerState>(
    'volume is optimistic and mute/play-pause go to the store',
    build: () => SpeakerBloc(store),
    seed: () => const SpeakerState(status: SpeakerStatus(playing: true)),
    act: (b) => b
      ..add(const SpeakerVolumeSet(.7))
      ..add(const SpeakerMuteToggled())
      ..add(const SpeakerPlayPausePressed()),
    verify: (b) {
      expect(b.state.status.volume, .7);
      verify(() => store.setVolume(.7)).called(1);
      verify(() => store.setMuted(true)).called(1);
      verify(() => store.pause()).called(1);
    },
  );

  blocTest<SpeakerBloc, SpeakerState>(
    'socket error goes offline and retries with backoff',
    build: () => SpeakerBloc(store, retryBase: const Duration(milliseconds: 10)),
    seed: () => const SpeakerState(host: '10.0.0.5'),
    act: (b) async {
      status.addError(Exception('boom'));
      await pumpEventQueue();
    },
    wait: const Duration(milliseconds: 100),
    verify: (b) => verify(() => store.connect('10.0.0.5')).called(greaterThanOrEqualTo(1)),
  );

  blocTest<SpeakerBloc, SpeakerState>(
    'manual host replaces the saved one and reconnects',
    build: () => SpeakerBloc(store),
    act: (b) => b.add(const SpeakerHostSet(' 10.0.0.9 ')),
    verify: (b) {
      expect(b.state.host, '10.0.0.9');
      verify(() => store.connect('10.0.0.9')).called(1);
      verifyNever(() => store.discover());
    },
  );
}
