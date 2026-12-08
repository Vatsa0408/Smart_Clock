import 'dart:convert';
import 'dart:io';

import 'package:equatable/equatable.dart';

typedef Hour = ({int at, int temp, int code, int pop}); // at = epoch seconds

/// at = local midnight of the day as epoch seconds shifted by the city's UTC offset (read it with isUtc: true).
typedef Day = ({int at, int high, int low, int code, int pop});

final class Weather extends Equatable {
  const Weather(
    this.temp,
    this.condition,
    this.high,
    this.low, {
    this.hourly = const [],
    this.rain15 = const [],
    this.daily = const [],
  });
  final int temp;
  final String condition;
  final int high;
  final int low;

  /// Next hours and 15-minute precipitation as (epoch seconds, mm); empty without detail.
  final List<Hour> hourly;
  final List<(int, double)> rain15;

  /// Next days incl. today; empty without detail or in an old cache.
  final List<Day> daily;

  factory Weather.fromJson(Map<String, dynamic> j) => Weather(
    j['t'] as int,
    j['c'] as String,
    j['h'] as int,
    j['l'] as int,
    hourly: [
      for (final h in (j['hr'] as List? ?? const []).cast<List>())
        (
          at: h[0] as int,
          temp: h[1] as int,
          code: h[2] as int,
          pop: h[3] as int,
        ),
    ],
    rain15: [
      for (final r in (j['r15'] as List? ?? const []).cast<List>())
        (r[0] as int, (r[1] as num).toDouble()),
    ],
    daily: [
      for (final d in (j['dy'] as List? ?? const []).cast<List>())
        (
          at: d[0] as int,
          high: d[1] as int,
          low: d[2] as int,
          code: d[3] as int,
          pop: d[4] as int,
        ),
    ],
  );

  Map<String, Object> toJson() => {
    't': temp,
    'c': condition,
    'h': high,
    'l': low,
    'hr': [
      for (final h in hourly) [h.at, h.temp, h.code, h.pop],
    ],
    'r15': [
      for (final (at, mm) in rain15) [at, mm],
    ],
    'dy': [
      for (final d in daily) [d.at, d.high, d.low, d.code, d.pop],
    ],
  };

  @override
  List<Object> get props => [temp, condition, high, low, hourly, rain15, daily];
}

/// Swap in a real source (Open-Meteo, Home Assistant) by implementing this.
/// [detail] adds the hourly and 15-minute data
abstract interface class WeatherStore {
  Future<Weather> fetch(double lat, double lon, {bool detail = false});
}

class SampleWeatherStore implements WeatherStore {
  const SampleWeatherStore();

  /// ponytail: lat above 40 means the sample home city (Kempten), anything else the sample world city.
  @override
  Future<Weather> fetch(double lat, double lon, {bool detail = false}) async =>
      lat > 40
      ? const Weather(14, 'Partly cloudy', 16, 8)
      : const Weather(27, 'Light rain', 29, 20);
}

/// Open-Meteo (no API key).
class OpenMeteoWeatherStore implements WeatherStore {
  const OpenMeteoWeatherStore();
  static final _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);

  @override
  Future<Weather> fetch(double lat, double lon, {bool detail = false}) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': '$lat',
      'longitude': '$lon',
      'current': 'temperature_2m,weather_code',
      'daily': detail
          ? 'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max'
          : 'temperature_2m_max,temperature_2m_min',
      'timezone': 'auto',
      'timeformat':
          'unixtime', // epoch seconds: no local-time parsing, DST-safe
      'forecast_days': detail
          ? '7'
          : '1', // 7 for the daily strip; hourly is capped by forecast_hours
      if (detail) ...{
        'hourly': 'temperature_2m,weather_code,precipitation_probability',
        'forecast_hours': '7',
        'minutely_15': 'precipitation',
        'forecast_minutely_15': '8',
      },
    });
    final res = await (await _http.getUrl(uri))
        .close()
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw HttpException('open-meteo ${res.statusCode}', uri: uri);
    }
    return parseOpenMeteo(
      jsonDecode(await res.transform(utf8.decoder).join())
          as Map<String, dynamic>,
    );
  }
}

Weather parseOpenMeteo(Map<String, dynamic> j) {
  final c = j['current'] as Map<String, dynamic>,
      d = j['daily'] as Map<String, dynamic>;
  final h = j['hourly'] as Map<String, dynamic>?,
      m = j['minutely_15'] as Map<String, dynamic>?;
  return Weather(
    (c['temperature_2m'] as num).round(),
    wmoLabel(c['weather_code'] as int),
    ((d['temperature_2m_max'] as List)[0] as num).round(),
    ((d['temperature_2m_min'] as List)[0] as num).round(),
    hourly: h == null
        ? const []
        : [
            for (final (i, t) in (h['time'] as List).indexed)
              (
                at: t as int,
                temp: ((h['temperature_2m'] as List)[i] as num).round(),
                code: (h['weather_code'] as List)[i] as int,
                pop: (((h['precipitation_probability'] as List)[i] ?? 0) as num)
                    .round(),
              ),
          ],
    daily: d['weather_code'] == null
        ? const []
        : [
            for (final (i, t) in (d['time'] as List).indexed)
              (
                at:
                    (t as int) +
                    ((j['utc_offset_seconds'] as num?)?.toInt() ?? 0),
                high: ((d['temperature_2m_max'] as List)[i] as num).round(),
                low: ((d['temperature_2m_min'] as List)[i] as num).round(),
                code: (d['weather_code'] as List)[i] as int,
                pop:
                    (((d['precipitation_probability_max'] as List)[i] ?? 0)
                            as num)
                        .round(),
              ),
          ],
    rain15: m == null
        ? const []
        : [
            for (final (i, t) in (m['time'] as List).indexed)
              (
                t as int,
                (((m['precipitation'] as List)[i] ?? 0) as num).toDouble(),
              ),
          ],
  );
}

/// "Raining now" / "Rain in 20 min" / null. Finished slots are skipped, so a cached
/// response stays correct for as long as it still covers now.
String? rainHint(List<(int, double)> slots, DateTime now) {
  final t = now.millisecondsSinceEpoch ~/ 1000;
  for (final (at, mm) in slots) {
    if (at + 900 <= t) continue; // slot finished
    if (mm < 0.1) continue; // ponytail: 0.1 mm threshold, tune on the device
    final mins = ((at - t) / 60).ceil();
    return mins <= 0 ? 'Raining now' : 'Rain in $mins min';
  }
  return null;
}

String wmoLabel(int code) => switch (code) {
  0 => 'Clear',
  1 || 2 => 'Partly cloudy',
  3 => 'Overcast',
  45 || 48 => 'Fog',
  >= 51 && <= 57 => 'Drizzle',
  >= 61 && <= 67 => 'Rain',
  >= 71 && <= 77 => 'Snow',
  >= 80 && <= 82 => 'Showers',
  85 || 86 => 'Snow showers',
  >= 95 => 'Thunderstorm',
  _ => 'Unknown',
};
