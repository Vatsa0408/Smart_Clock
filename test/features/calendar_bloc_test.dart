import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_clock/features/calendar/calendar_bloc.dart';
import 'package:smart_clock/features/calendar/calendar_ics.dart';
import 'package:smart_clock/features/calendar/calendar_store.dart';

class _MockStorage extends Mock implements Storage {}

class _MockStore extends Mock implements CalendarStore {}

const _secret = 'https://calendar.example/secret-token.ics';
const AgendaEvent _ev = (title: 'Dentist', startMs: 1000, endMs: 2000, allDay: false);

void main() {
  late _MockStore store;
  setUp(() {
    final storage = _MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
    store = _MockStore();
    registerFallbackValue(DateTime(2026));
  });

  CalendarBloc build() => CalendarBloc(store, retryBase: const Duration(hours: 1));

  blocTest<CalendarBloc, CalendarState>(
    'no URL gives configured: false',
    setUp: () => when(() => store.url()).thenAnswer((_) async => null),
    build: build,
    act: (b) => b.add(const CalendarRequested()),
    expect: () => [const CalendarState(configured: false)],
  );

  blocTest<CalendarBloc, CalendarState>(
    'fetch success emits events',
    setUp: () {
      when(() => store.url()).thenAnswer((_) async => _secret);
      when(() => store.fetch(any(), any())).thenAnswer((_) async => [_ev]);
    },
    build: build,
    act: (b) => b.add(const CalendarRequested()),
    verify: (b) => expect(b.state.events, [_ev]),
  );

  blocTest<CalendarBloc, CalendarState>(
    'fetch failure keeps the old events and sets error',
    setUp: () {
      when(() => store.url()).thenAnswer((_) async => _secret);
      when(() => store.fetch(any(), any())).thenThrow(Exception('boom'));
    },
    build: build,
    seed: () => CalendarState(events: const [_ev], fetchedAt: DateTime(2026)),
    act: (b) => b.add(const CalendarRequested()),
    verify: (b) {
      expect(b.state.events, [_ev]);
      expect(b.state.error, isTrue);
    },
  );

  blocTest<CalendarBloc, CalendarState>(
    'saving a URL clears the events, then refetches',
    setUp: () {
      when(() => store.saveUrl(any())).thenAnswer((_) async {});
      when(() => store.url()).thenAnswer((_) async => null);
    },
    build: build,
    seed: () => const CalendarState(events: [_ev]),
    act: (b) => b.add(const CalendarUrlSaved(' $_secret ')),
    expect: () => [const CalendarState(), const CalendarState(configured: false)],
    verify: (_) => verify(() => store.saveUrl(_secret)).called(1),
  );

  test('JSON round-trips, has a fixed prefix and never contains the URL', () {
    final b = build();
    addTearDown(b.close);
    final s = CalendarState(events: const [_ev], fetchedAt: DateTime.utc(2026));
    final json = b.toJson(s)!;
    expect(b.fromJson(json), s);
    expect(json.toString(), isNot(contains('http')));
    expect(b.storagePrefix, 'CalendarBloc');
  });
}
