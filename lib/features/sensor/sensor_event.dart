part of 'sensor_bloc.dart';

sealed class SensorEvent {
  const SensorEvent();
}

/// Loads the room config and starts listening for readings.
final class SensorRequested extends SensorEvent {
  const SensorRequested();
}

/// [mac] '' removes the room; an empty [key] keeps the stored one.
final class SensorConfigSaved extends SensorEvent {
  const SensorConfigSaved(this.room, this.mac, this.key);
  final String room, mac, key;
}
