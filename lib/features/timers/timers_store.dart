import '../../shared/sound.dart' as sound;

/// Clock and chime behind one seam, so the bloc test can fake both.
class TimersStore {
  const TimersStore();
  DateTime now() => DateTime.now();
  Future<void> chime() => sound.chime('timer');
}
