part of 'clock_bloc.dart';

final class ClockState extends Equatable {
  const ClockState({required this.now, this.hour24 = true});
  final DateTime now;
  final bool hour24;

  ClockState copyWith({DateTime? now, bool? hour24}) =>
      ClockState(now: now ?? this.now, hour24: hour24 ?? this.hour24);

  @override
  List<Object> get props => [now, hour24];
}

bool isKnownZone(String id) {
  try {
    tz.getLocation(id);
    return true;
  } catch (_) {
    return false;
  }
}

/// Wall time in [zoneId]; falls back to Asia/Kolkata for an unknown id (old or corrupt settings).
tz.TZDateTime zoned(DateTime now, String zoneId) =>
    tz.TZDateTime.from(now, tz.getLocation(isKnownZone(zoneId) ? zoneId : 'Asia/Kolkata'));

/// Offset of [other] (wall time elsewhere) relative to the device zone, e.g. "5 h 30 min ahead".
String offsetLabel(DateTime local, DateTime other) {
  final l = DateTime(local.year, local.month, local.day, local.hour, local.minute);
  final o = DateTime(other.year, other.month, other.day, other.hour, other.minute);
  final diff = o.difference(l).inMinutes;
  if (diff == 0) return 'same time';
  final abs = diff.abs();
  final mins = abs % 60 > 0 ? ' ${abs % 60} min' : '';
  final text = '${abs ~/ 60} h$mins ${diff > 0 ? 'ahead' : 'behind'}';
  final dayDiff = DateTime(o.year, o.month, o.day).difference(DateTime(l.year, l.month, l.day)).inDays;
  return switch (dayDiff) {
    > 0 => '$text · tomorrow',
    < 0 => '$text · yesterday',
    _ => text,
  };
}
