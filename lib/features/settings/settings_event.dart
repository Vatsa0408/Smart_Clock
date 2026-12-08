part of 'settings_bloc.dart';

sealed class SettingsEvent {
  const SettingsEvent();
}

final class SettingsNightScheduleChanged extends SettingsEvent {
  const SettingsNightScheduleChanged({
    this.startMin,
    this.endMin,
    this.brightness,
  });
  final int? startMin, endMin;
  final double? brightness;
}

final class SettingsLowBatteryChanged extends SettingsEvent {
  const SettingsLowBatteryChanged(this.pct);
  final int pct;
}

final class SettingsOverheatChanged extends SettingsEvent {
  const SettingsOverheatChanged(this.c);
  final double c;
}

final class SettingsBurnInToggled extends SettingsEvent {
  const SettingsBurnInToggled(this.on);
  final bool on;
}

final class SettingsHomeAppPickerOpened extends SettingsEvent {
  const SettingsHomeAppPickerOpened();
}

final class SettingsAndroidSettingsOpened extends SettingsEvent {
  const SettingsAndroidSettingsOpened();
}

final class SettingsNightAutoToggled extends SettingsEvent {
  const SettingsNightAutoToggled(this.on);
  final bool on;
}

final class SettingsKeepProtectToggled extends SettingsEvent {
  const SettingsKeepProtectToggled(this.on);
  final bool on;
}

final class SettingsAmbientToggled extends SettingsEvent {
  const SettingsAmbientToggled(this.on);
  final bool on;
}

final class SettingsHomePlaceSet extends SettingsEvent {
  const SettingsHomePlaceSet(this.place);
  final Place place;
}

final class SettingsWorldPlaceSet extends SettingsEvent {
  const SettingsWorldPlaceSet(this.place);
  final Place place;
}

final class SettingsSensorOffsetSet extends SettingsEvent {
  const SettingsSensorOffsetSet(this.room, this.dT, this.dH);
  final String room;
  final double dT, dH;
}

final class SettingsFahrenheitToggled extends SettingsEvent {
  const SettingsFahrenheitToggled(this.on);
  final bool on;
}

/// Starts the LAN form (one-time token); the URL lands in [SettingsState.configUrl].
final class SettingsPhoneConfigStarted extends SettingsEvent {
  const SettingsPhoneConfigStarted();
}

final class SettingsPhoneConfigStopped extends SettingsEvent {
  const SettingsPhoneConfigStopped();
}

final class _SettingsPhoneConfigApplied extends SettingsEvent {
  const _SettingsPhoneConfigApplied(this.keys);
  final List<String> keys;
}
