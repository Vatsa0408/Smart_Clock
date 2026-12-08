import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _battery = MethodChannel('smart_clock/battery'); // native "playSound" lives in MainActivity

/// Test seam: tests replace this to observe chimes.
Future<void> Function(String type) chime = playSound;

/// Android: the notification tone. Windows: the system alert sound.
Future<void> playSound(String type) async {
  try {
    if (Platform.isAndroid) {
      await _battery.invokeMethod<void>('playSound', type);
    } else if (Platform.isWindows) {
      await SystemSound.play(SystemSoundType.alert);
    }
  } catch (e) {
    debugPrint('playSound($type) failed: $e'); // -> diagnostics log
  }
}
