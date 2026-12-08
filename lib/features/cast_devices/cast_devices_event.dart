part of 'cast_devices_bloc.dart';

sealed class CastDevicesEvent {
  const CastDevicesEvent();
}

final class CastDevicesScanned extends CastDevicesEvent {
  const CastDevicesScanned();
}
