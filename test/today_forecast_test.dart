import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_clock/features/clock/clock_bloc.dart';
import 'package:smart_clock/features/settings/settings_bloc.dart';
import 'package:smart_clock/features/settings/settings_store.dart';
import 'package:smart_clock/features/weather/view/today_forecast.dart';
import 'package:smart_clock/features/weather/weather_bloc.dart';
import 'package:smart_clock/features/weather/weather_store.dart';

class _MockStorage extends Mock implements Storage {}

class _Store implements WeatherStore {
  @override
  Future<Weather> fetch(double lat, double lon, {bool detail = false}) async {
    final home = lat > 40;
    // 1762732800 = Mon 2025-11-10 00:00 (shifted); the world city's first day is a Wednesday.
    return Weather(1, 'x', 1, 0, daily: [(at: home ? 1762732800 : 1762905600, high: home ? 11 : 31, low: 5, code: 61, pop: 40)]);
  }
}

void main() {
  testWidgets('daily strip follows the home/world dropdown', (tester) async {
    final storage = _MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => ClockBloc()),
        BlocProvider(create: (_) => SettingsBloc(const SettingsStore())),
        BlocProvider(create: (_) => WeatherBloc(_Store())..add(const WeatherLocationsSet(47.7, 10.3, 12.9, 77.5))),
      ],
      child: const MaterialApp(home: Scaffold(body: SizedBox(width: 1216, height: 468, child: TodayForecast()))),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Kempten · Germany'), findsOneWidget);
    expect(find.text('Mon'), findsOneWidget);
    expect(find.text('11° / 5°'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);

    await tester.tap(find.text('Kempten · Germany'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bangalore · India').last);
    await tester.pumpAndSettle();
    expect(find.text('Wed'), findsOneWidget);
    expect(find.text('31° / 5°'), findsOneWidget);
  });
}
