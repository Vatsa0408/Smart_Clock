import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/ui.dart';
import '../messages_bloc.dart';

/// Top-of-screen pill for the newest unread ntfy message ("+2" = older unread); tap dismisses.
class MessageBanner extends StatelessWidget {
  const MessageBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final (m, more) = context.select((MessagesBloc b) => (b.state.current, b.state.unread.length - 1));
    if (m == null) return const SizedBox.shrink();
    return Positioned(
      top: 16,
      left: 0,
      right: 0,
      child: Center(
        child: GestureDetector(
          onTap: () => context.read<MessagesBloc>().add(MessageDismissed(m.id)),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 900),
            padding: const EdgeInsets.fromLTRB(28, 14, 28, 14),
            decoration: BoxDecoration(color: const Color(0xFF2B2930), borderRadius: BorderRadius.circular(32)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 18,
              children: [
                const Icon(Icons.notifications, size: 36, color: kPrimary),
                Flexible(
                  child: Text(
                    m.title == null || m.title!.isEmpty ? m.body : '${m.title} · ${m.body}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: flex(30, 500, Colors.white),
                  ),
                ),
                if (more > 0) Text('+$more', style: flex(26, 600, kPrimary)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
