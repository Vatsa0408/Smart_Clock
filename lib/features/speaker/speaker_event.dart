part of 'speaker_bloc.dart';

sealed class SpeakerEvent {
  const SpeakerEvent();
}

/// Connect to the saved host, or discover one first.
final class SpeakerStarted extends SpeakerEvent {
  const SpeakerStarted();
}

/// Manual IP (mDNS blocked); empty clears it and rediscovers.
final class SpeakerHostSet extends SpeakerEvent {
  const SpeakerHostSet(this.host);
  final String host;
}

final class SpeakerVolumeSet extends SpeakerEvent {
  const SpeakerVolumeSet(this.level);
  final double level;
}

final class SpeakerMuteToggled extends SpeakerEvent {
  const SpeakerMuteToggled();
}

final class SpeakerPlayPausePressed extends SpeakerEvent {
  const SpeakerPlayPausePressed();
}

final class SpeakerStopPressed extends SpeakerEvent {
  const SpeakerStopPressed();
}

final class _SpeakerStatusReceived extends SpeakerEvent {
  const _SpeakerStatusReceived(this.status);
  final SpeakerStatus status;
}

final class _SpeakerLost extends SpeakerEvent {
  const _SpeakerLost(this.reason);
  final Object reason;
}
