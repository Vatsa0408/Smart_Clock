part of 'cast_devices_bloc.dart';

sealed class CastDevicesEvent {
  const CastDevicesEvent();
}

final class CastDevicesScanned extends CastDevicesEvent {
  const CastDevicesScanned();
}

final class CastVolumeSet extends CastDevicesEvent {
  const CastVolumeSet(this.host, this.level);
  final String host;
  final double level;
}

final class CastMuteToggled extends CastDevicesEvent {
  const CastMuteToggled(this.host);
  final String host;
}
