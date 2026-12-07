import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../speaker_bloc.dart';
import 'speaker_sheet.dart';

/// Home page card: name, now playing, volume slider, mute and play/pause. The gear opens [SpeakerSheet].
class SpeakerCard extends StatelessWidget {
  const SpeakerCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SpeakerBloc>().state;
    final bloc = context.read<SpeakerBloc>();
    final st = s.status;
    final online = s.connection == SpeakerConnection.connected;
    final sub = switch (s.connection) {
      SpeakerConnection.searching => 'Searching...',
      SpeakerConnection.offline => 'Offline',
      SpeakerConnection.connected => st.artist ?? 'Volume ${(st.volume * 100).round()}%',
    };
    return Opacity(
      opacity: online ? 1 : .5,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: kSurfaceHi, borderRadius: BorderRadius.circular(40)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.speaker, color: kPrimary),
              const SizedBox(width: 12),
              Expanded(child: Text(s.name ?? 'Nest Mini', style: flex(22, 600, kMuted), overflow: TextOverflow.ellipsis)),
              IconButton(
                tooltip: 'Speaker settings',
                icon: const Icon(Icons.settings, color: kMuted),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => BlocProvider.value(value: bloc, child: const SpeakerSheet()),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            Text(online ? (st.title ?? st.app ?? 'Idle') : sub,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: flex(28, 600, Colors.white, height: 1.1)),
            if (online && st.title != null) Text(sub, style: flex(18, 500, kMuted), overflow: TextOverflow.ellipsis),
            const Spacer(),
            Slider(
              value: st.volume.clamp(0.0, 1.0),
              divisions: 20,
              onChanged: online ? (v) => bloc.add(SpeakerVolumeSet(v)) : null,
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 8, children: [
              IconButton(
                tooltip: st.muted ? 'Unmute' : 'Mute',
                iconSize: 32,
                icon: Icon(st.muted ? Icons.volume_off : Icons.volume_up),
                onPressed: online ? () => bloc.add(const SpeakerMuteToggled()) : null,
              ),
              if (st.canPlayPause)
                IconButton(
                  tooltip: st.playing ? 'Pause' : 'Play',
                  iconSize: 40,
                  icon: Icon(st.playing ? Icons.pause_circle : Icons.play_circle),
                  onPressed: () => bloc.add(const SpeakerPlayPausePressed()),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}
