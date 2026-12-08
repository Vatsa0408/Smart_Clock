part of 'weather_bloc.dart';

final class WeatherState extends Equatable {
  const WeatherState({
    this.local,
    this.world,
    this.loc,
    this.fetchedAt,
    this.error = false,
  });
  final Weather? local;
  final Weather? world;

  /// [homeLat, homeLon, worldLat, worldLon] the data belongs to; null until the first LocationsSet.
  final List<double>? loc;
  final DateTime? fetchedAt;

  /// Last refresh failed; [local]/[world] still hold the last good data.
  final bool error;

  WeatherState copyWith({bool? error}) => WeatherState(
    local: local,
    world: world,
    loc: loc,
    fetchedAt: fetchedAt,
    error: error ?? this.error,
  );

  @override
  List<Object?> get props => [local, world, loc, fetchedAt, error];
}
