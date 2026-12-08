part of 'cast_devices_bloc.dart';

final class CastDevicesState extends Equatable {
  const CastDevicesState({this.devices = const [], this.scanning = false});
  final List<CastDevice> devices;
  final bool scanning;

  @override
  List<Object?> get props => [devices, scanning];
}
