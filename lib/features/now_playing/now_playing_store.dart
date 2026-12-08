import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';

/// Android MediaSessionManager over channels; an empty stream elsewhere (Windows).
class NowPlayingStore {
  const NowPlayingStore();
  static const _events = EventChannel('smart_clock/now_playing/events');
  static const _ch = MethodChannel('smart_clock/now_playing');

  Stream<Map<Object?, Object?>> watch() => Platform.isAndroid
      ? _events.receiveBroadcastStream().map((e) => e as Map<Object?, Object?>)
      : const Stream.empty();

  Future<void> transport(String action) async {
    if (Platform.isAndroid) await _ch.invokeMethod<void>('transport', action);
  }

  /// Launches the streaming app (YouTube Music, Spotify...) by package.
  Future<void> openApp(String package) async {
    if (!Platform.isAndroid) return;
    try {
      await AndroidIntent(
        action: 'android.intent.action.MAIN',
        category: 'android.intent.category.LAUNCHER',
        package: package,
        flags: const [0x10000000], // FLAG_ACTIVITY_NEW_TASK
      ).launch();
    } catch (_) {}
  }

  Future<void> openAccessSettings() async {
    if (Platform.isAndroid) await _ch.invokeMethod<void>('openAccessSettings');
  }
}
