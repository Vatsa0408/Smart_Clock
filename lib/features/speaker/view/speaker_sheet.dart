import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../speaker_bloc.dart';

/// Stop casting and pin the speaker by IP (for networks where mDNS is blocked).
class SpeakerSheet extends StatelessWidget {
  const SpeakerSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<SpeakerBloc>();
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          FilledButton.icon(
            onPressed: () {
              bloc.add(const SpeakerStopPressed());
              Navigator.pop(context);
            },
            icon: const Icon(Icons.stop),
            label: const Text('Stop casting'),
          ),
          TextField(
            controller: TextEditingController(text: bloc.state.host),
            decoration: const InputDecoration(labelText: 'Speaker IP (optional)', border: OutlineInputBorder()),
            keyboardType: TextInputType.number,
            onSubmitted: (v) {
              bloc.add(SpeakerHostSet(v));
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}
