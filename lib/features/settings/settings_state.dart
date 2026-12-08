part of 'settings_bloc.dart';

final class SettingsState extends Equatable {
  const SettingsState({
    this.nightStartMin = 22 * 60,
    this.nightEndMin = 7 * 60,
    this.nightBrightness = 0.1,
    this.lowBatteryPct = 20,
    this.overheatC = 45.0,
    this.burnInOrbit = true,
    this.nightAuto = true,
    this.ambient = true,
    this.keepProtect = true,
    this.homeLat = 47.7267,
    this.homeLon = 10.3139,
    this.homeLabel = 'Kempten · Germany',
    this.worldLat = 12.97,
    this.worldLon = 77.59,
    this.worldLabel = 'Bangalore · India',
    this.worldZone = 'Asia/Kolkata',
    this.sensorOffsets = const {},
    this.fahrenheit = false,
    this.configUrl = '',
    this.configRevision = 0,
    this.appliedKeys = const [],
  });

  final int nightStartMin, nightEndMin, lowBatteryPct;
  final double nightBrightness;
  final double overheatC;
  final bool burnInOrbit;

  /// Display only: room -> (dT in C, dRH in %). Raw readings stay raw in SensorBloc.
  final Map<String, (double, double)> sensorOffsets;
  final bool fahrenheit;

  /// Runtime only (never in JSON): phone-config URL ('' = stopped), a counter bumped per apply, and the keys it changed.
  final String configUrl;
  final int configRevision;
  final List<String> appliedKeys;
  (double, double) offsetFor(String room) => sensorOffsets[room] ?? (0, 0);

  /// Night mode starts by itself in the window / dims with room light (stored only: no light-sensor source yet).
  final bool nightAuto, ambient;

  /// Keep Samsung Protect battery (85 % hold) ON; the alert level reuses [lowBatteryPct].
  final bool keepProtect;
  /// Home city (weather, pill) and second city (world clock, weather). The local clock uses the device zone.
  final double homeLat, homeLon, worldLat, worldLon;
  final String homeLabel, worldLabel, worldZone;

  SettingsState copyWith({
    int? nightStartMin,
    int? nightEndMin,
    double? nightBrightness,
    int? lowBatteryPct,
    double? overheatC,
    bool? burnInOrbit,
    bool? nightAuto,
    bool? ambient,
    bool? keepProtect,
    double? homeLat,
    double? homeLon,
    String? homeLabel,
    double? worldLat,
    double? worldLon,
    String? worldLabel,
    String? worldZone,
    Map<String, (double, double)>? sensorOffsets,
    bool? fahrenheit,
    String? configUrl,
    int? configRevision,
    List<String>? appliedKeys,
  }) => SettingsState(
    nightStartMin: nightStartMin ?? this.nightStartMin,
    nightEndMin: nightEndMin ?? this.nightEndMin,
    nightBrightness: nightBrightness ?? this.nightBrightness,
    lowBatteryPct: lowBatteryPct ?? this.lowBatteryPct,
    overheatC: overheatC ?? this.overheatC,
    burnInOrbit: burnInOrbit ?? this.burnInOrbit,
    nightAuto: nightAuto ?? this.nightAuto,
    ambient: ambient ?? this.ambient,
    keepProtect: keepProtect ?? this.keepProtect,
    homeLat: homeLat ?? this.homeLat,
    homeLon: homeLon ?? this.homeLon,
    homeLabel: homeLabel ?? this.homeLabel,
    worldLat: worldLat ?? this.worldLat,
    worldLon: worldLon ?? this.worldLon,
    worldLabel: worldLabel ?? this.worldLabel,
    worldZone: worldZone ?? this.worldZone,
    sensorOffsets: sensorOffsets ?? this.sensorOffsets,
    fahrenheit: fahrenheit ?? this.fahrenheit,
    configUrl: configUrl ?? this.configUrl,
    configRevision: configRevision ?? this.configRevision,
    appliedKeys: appliedKeys ?? this.appliedKeys,
  );

  /// Primitives only, and never secrets (bindkeys, tokens): those go to a file.
  Map<String, Object> toJson() => {
    'ns': nightStartMin,
    'ne': nightEndMin,
    'nb': nightBrightness,
    'lb': lowBatteryPct,
    'oh': overheatC,
    'bo': burnInOrbit,
    'na': nightAuto,
    'am': ambient,
    'cp': keepProtect,
    'hl': homeLat,
    'hn': homeLon,
    'hc': homeLabel,
    'wl': worldLat,
    'wn': worldLon,
    'wc': worldLabel,
    'wz': worldZone,
    'co': {for (final MapEntry(:key, :value) in sensorOffsets.entries) key: [value.$1, value.$2]},
    'f': fahrenheit,
  };

  /// Each key falls back to its default, so adding fields later needs no migration.
  factory SettingsState.fromJson(Map<String, dynamic> j) => SettingsState(
    nightStartMin: (j['ns'] as num?)?.toInt() ?? 22 * 60,
    nightEndMin: (j['ne'] as num?)?.toInt() ?? 7 * 60,
    nightBrightness: (j['nb'] as num?)?.toDouble() ?? 0.1,
    lowBatteryPct: (j['lb'] as num?)?.toInt() ?? 20,
    overheatC: (j['oh'] as num?)?.toDouble() ?? 45.0,
    burnInOrbit: j['bo'] as bool? ?? true,
    nightAuto: j['na'] as bool? ?? true,
    ambient: j['am'] as bool? ?? true,
    keepProtect: j['cp'] as bool? ?? true,
    homeLat: (j['hl'] as num?)?.toDouble() ?? 47.7267,
    homeLon: (j['hn'] as num?)?.toDouble() ?? 10.3139,
    homeLabel: j['hc'] as String? ?? 'Kempten · Germany',
    worldLat: (j['wl'] as num?)?.toDouble() ?? 12.97,
    worldLon: (j['wn'] as num?)?.toDouble() ?? 77.59,
    worldLabel: j['wc'] as String? ?? 'Bangalore · India',
    worldZone: j['wz'] as String? ?? 'Asia/Kolkata',
    sensorOffsets: {
      for (final MapEntry(:key, :value) in (j['co'] as Map? ?? const {}).entries)
        key as String: ((value[0] as num).toDouble(), (value[1] as num).toDouble()),
    },
    fahrenheit: j['f'] as bool? ?? false,
  );

  @override
  List<Object> get props => [
    homeLat,
    homeLon,
    homeLabel,
    worldLat,
    worldLon,
    worldLabel,
    worldZone,
    nightStartMin,
    nightEndMin,
    nightBrightness,
    lowBatteryPct,
    overheatC,
    burnInOrbit,
    nightAuto,
    ambient,
    keepProtect,
    sensorOffsets,
    fahrenheit,
    configUrl,
    configRevision,
    appliedKeys,
  ];
}
