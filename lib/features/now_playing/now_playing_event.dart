part of 'now_playing_bloc.dart';

sealed class NowPlayingEvent {
  const NowPlayingEvent();
}

final class NowPlayingStarted extends NowPlayingEvent {
  const NowPlayingStarted();
}

final class NowPlayingAccessRequested extends NowPlayingEvent {
  const NowPlayingAccessRequested();
}

/// Opens the app that is streaming the current track.
final class NowPlayingOpenRequested extends NowPlayingEvent {
  const NowPlayingOpenRequested();
}

final class NowPlayingTransportPressed extends NowPlayingEvent {
  const NowPlayingTransportPressed(
    this.action,
  ); // 'play' | 'pause' | 'next' | 'previous'
  final String action;
}
