import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_clock/features/clock/clock_bloc.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;

class _MockStorage extends Mock implements Storage {}

void main() {
  setUpAll(tzdata.initializeTimeZones);
  setUp(() {
    final storage = _MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
  });

  test('storagePrefix is obfuscation-proof', () {
    expect(ClockBloc().storagePrefix, 'ClockBloc');
  });

  test('zoned follows DST and falls back to Kolkata for unknown zones', () {
    expect(zoned(DateTime.utc(2026, 3, 29, 0, 30), 'Europe/Berlin').hour, 1);
    expect(zoned(DateTime.utc(2026, 3, 29, 1, 30), 'Europe/Berlin').hour, 3); // DST jump
    expect(zoned(DateTime.utc(2026, 1, 1, 12), 'Mars/Base').hour, 17);
    expect(isKnownZone('Mars/Base'), isFalse);
  });

  test('offsetLabel keeps the India cases', () {
    final now = DateTime.utc(2026, 1, 1, 12); // 12:00 UTC -> 17:30 IST
    expect(offsetLabel(now, zoned(now, 'Asia/Kolkata')), startsWith('5 h 30 min ahead'));
    expect(offsetLabel(now, now), 'same time');
  });

  blocTest<ClockBloc, ClockState>(
    'toggles 24h/12h format',
    build: ClockBloc.new,
    act: (b) => b.add(const ClockFormatToggled()),
    expect: () => [isA<ClockState>().having((s) => s.hour24, 'hour24', false)],
  );
}
