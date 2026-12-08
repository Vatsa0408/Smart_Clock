part of 'device_battery_bloc.dart';

final class DeviceBatteryState extends Equatable {
  const DeviceBatteryState({
    this.level,
    this.isCharging = false,
    this.plugged = false,
    this.currentMa,
    this.tempC,
    this.low = false,
    this.overheat = false,
    this.lowPct = 20,
    this.overheatC = 45.0,
    this.night = false,
    this.fullSince,
    this.care = false,
  });

  final int? level;
  final bool isCharging;
  final bool plugged;
  final int? currentMa;
  final double? tempC;
  final bool low;
  final bool overheat;
  final int lowPct;
  final double overheatC;
  final bool night;

  /// Plugged in (any source, also when full). [fullSince]: plugged at 95 %+ since then; [care]: that lasted too long.
  final bool care;
  final DateTime? fullSince;

  DeviceBatteryState copyWith({
    int? level,
    bool? isCharging,
    bool? plugged,
    int? currentMa,
    double? tempC,
    bool? low,
    bool? overheat,
    int? lowPct,
    double? overheatC,
    bool? night,
    DateTime? fullSince,
    bool clearFullSince = false,
    bool? care,
  }) =>
      DeviceBatteryState(
        level: level ?? this.level,
        isCharging: isCharging ?? this.isCharging,
        plugged: plugged ?? this.plugged,
        currentMa: currentMa ?? this.currentMa,
        tempC: tempC ?? this.tempC,
        low: low ?? this.low,
        overheat: overheat ?? this.overheat,
        lowPct: lowPct ?? this.lowPct,
        overheatC: overheatC ?? this.overheatC,
        night: night ?? this.night,
        fullSince: clearFullSince ? null : fullSince ?? this.fullSince,
        care: care ?? this.care,
      );

  @override
  List<Object?> get props => [level, isCharging, plugged, currentMa, tempC, low, overheat, lowPct, overheatC, night, fullSince, care];
}
