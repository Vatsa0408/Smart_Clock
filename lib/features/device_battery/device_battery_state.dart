part of 'device_battery_bloc.dart';

final class DeviceBatteryState extends Equatable {
  const DeviceBatteryState({
    this.level,
    this.isCharging = false,
    this.tempC,
    this.low = false,
    this.overheat = false,
    this.lowPct = 20,
    this.overheatC = 45.0,
    this.night = false,
    this.plugged = false,
    this.fullSince,
    this.care = false,
  });

  final int? level;
  final bool isCharging;
  final double? tempC;
  final bool low;
  final bool overheat;
  final int lowPct;
  final double overheatC;
  final bool night;

  /// Plugged in (any source, also when full). [fullSince]: plugged at 95 %+ since then; [care]: that lasted too long.
  final bool plugged, care;
  final DateTime? fullSince;

  DeviceBatteryState copyWith({
    int? level,
    bool? isCharging,
    double? tempC,
    bool? low,
    bool? overheat,
    int? lowPct,
    double? overheatC,
    bool? night,
    bool? plugged,
    DateTime? fullSince,
    bool clearFullSince = false,
    bool? care,
  }) =>
      DeviceBatteryState(
        level: level ?? this.level,
        isCharging: isCharging ?? this.isCharging,
        tempC: tempC ?? this.tempC,
        low: low ?? this.low,
        overheat: overheat ?? this.overheat,
        lowPct: lowPct ?? this.lowPct,
        overheatC: overheatC ?? this.overheatC,
        night: night ?? this.night,
        plugged: plugged ?? this.plugged,
        fullSince: clearFullSince ? null : fullSince ?? this.fullSince,
        care: care ?? this.care,
      );

  @override
  List<Object?> get props => [level, isCharging, tempC, low, overheat, lowPct, overheatC, night, plugged, fullSince, care];
}
