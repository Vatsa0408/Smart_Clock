import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_clock/features/timers/timers_bloc.dart';
import 'package:smart_clock/features/timers/timers_store.dart';

class _MockStorage extends Mock implements Storage {}

class _FakeStore extends TimersStore {
  _FakeStore(this.t);
  DateTime t;
  int chimes = 0;
  @override
  DateTime now() => t;
  @override
  Future<void> chime() async => chimes++;
}

void main() {
  late _FakeStore store;
  setUp(() {
    final storage = _MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
    store = _FakeStore(DateTime(2026, 1, 1, 12));
  });

  TimersBloc make() => TimersBloc(store, const Duration(seconds: 15));

  test('storagePrefix is fixed', () => expect(make().storagePrefix, 'TimersBloc'));

  test('four starts keep three; time left comes from endsAt', () async {
    final b = make();
    addTearDown(b.close);
    for (var i = 0; i < 4; i++) {
      b.add(const TimerAdded(5));
    }
    await pumpEventQueue();
    expect(b.state.timers, hasLength(3));
    store.t = store.t.add(const Duration(seconds: 61));
    expect(b.state.timers.first.leftSec(store.t), 239);
  });

  test('rings with one chime, repeats every 15 s, stops on dismiss', () async {
    final b = make();
    addTearDown(b.close);
    b.add(const TimerAdded(1, 'Tea'));
    await pumpEventQueue();
    store.t = store.t.add(const Duration(seconds: 61));
    b.add(const TimersTicked());
    await pumpEventQueue();
    expect(b.state.ringing, {b.state.timers.single.id});
    expect(store.chimes, 1);
    store.t = store.t.add(const Duration(seconds: 5));
    b.add(const TimersTicked());
    await pumpEventQueue();
    expect(store.chimes, 1);
    store.t = store.t.add(const Duration(seconds: 12));
    b.add(const TimersTicked());
    await pumpEventQueue();
    expect(store.chimes, 2);
    b.add(TimerRemoved(b.state.timers.single.id));
    store.t = store.t.add(const Duration(seconds: 30));
    b.add(const TimersTicked());
    await pumpEventQueue();
    expect(b.state.ringing, isEmpty);
    expect(b.state.timers, isEmpty);
    expect(store.chimes, 2);
  });

  test('restart: stale timer rings silently, future timer fires later; json round-trips', () async {
    final b = make();
    addTearDown(b.close);
    final end = store.t.millisecondsSinceEpoch;
    final json = {
      'seq': 3,
      't': [
        [1, 'old', 300, end - 10 * 60000],
        [2, 'soon', 300, end + 30000],
      ],
    };
    final s = b.fromJson(json)!;
    expect(b.toJson(s), json);
    b.emit(s);
    b.add(const TimersTicked());
    await pumpEventQueue();
    expect(b.state.ringing, {1});
    expect(store.chimes, 0);
    store.t = store.t.add(const Duration(seconds: 31));
    b.add(const TimersTicked());
    await pumpEventQueue();
    expect(b.state.ringing, {1, 2});
    expect(store.chimes, 1);
  });

  test('stopwatch runs and resets', () async {
    final b = make();
    addTearDown(b.close);
    b.add(const StopwatchToggled());
    b.add(const TimersTicked());
    await pumpEventQueue();
    expect(b.state.swSec, 1);
    b.add(const StopwatchReset());
    await pumpEventQueue();
    expect(b.state.swSec, 0);
  });
}
