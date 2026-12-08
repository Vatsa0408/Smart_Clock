part of 'weather_bloc.dart';

sealed class WeatherEvent {
  const WeatherEvent();
}

final class WeatherRequested extends WeatherEvent {
  const WeatherRequested();
}

final class WeatherLocationsSet extends WeatherEvent {
  const WeatherLocationsSet(
    this.homeLat,
    this.homeLon,
    this.worldLat,
    this.worldLon,
  );
  final double homeLat, homeLon, worldLat, worldLon;
}
