part of 'smart_plug_bloc.dart';

sealed class SmartPlugEvent {
  const SmartPlugEvent();
}

final class SmartPlugStarted extends SmartPlugEvent {
  const SmartPlugStarted();
}

final class SmartPlugRefreshed extends SmartPlugEvent {
  const SmartPlugRefreshed();
}

final class SmartPlugSwitched extends SmartPlugEvent {
  const SmartPlugSwitched(this.id, this.on);
  final String id;
  final bool on;
}

final class SmartPlugScanned extends SmartPlugEvent {
  const SmartPlugScanned();
}

final class SmartPlugConfigSaved extends SmartPlugEvent {
  const SmartPlugConfigSaved(this.json);
  final String json;
}

final class SmartPlugRemoved extends SmartPlugEvent {
  const SmartPlugRemoved(this.id);
  final String id;
}
