part of 'messages_bloc.dart';

final class MessagesState extends Equatable {
  const MessagesState({
    this.messages = const [],
    this.lastId,
    this.unread = const [],
    this.configured = false,
    this.connected = false,
  });

  /// Newest last, at most [keep].
  final List<NtfyMessage> messages;
  final String? lastId;
  final List<String> unread;
  final bool configured, connected;

  static const keep = 20;

  /// The newest unread message, for the banner.
  NtfyMessage? get current {
    for (final m in messages.reversed) {
      if (unread.contains(m.id)) return m;
    }
    return null;
  }

  /// Skips duplicate ids (the `since=` replay).
  MessagesState add(NtfyMessage m) {
    if (messages.any((x) => x.id == m.id)) return this;
    return copyWith(
      messages: [...messages, m].takeLast(keep),
      lastId: m.id,
      unread: [...unread, m.id],
    );
  }

  MessagesState dismiss(String id) => copyWith(unread: [...unread]..remove(id));

  MessagesState copyWith({
    List<NtfyMessage>? messages,
    String? lastId,
    List<String>? unread,
    bool? configured,
    bool? connected,
  }) => MessagesState(
    messages: messages ?? this.messages,
    lastId: lastId ?? this.lastId,
    unread: unread ?? this.unread,
    configured: configured ?? this.configured,
    connected: connected ?? this.connected,
  );

  @override
  List<Object?> get props => [messages, lastId, unread, configured, connected];
}

extension on List<NtfyMessage> {
  List<NtfyMessage> takeLast(int n) => length <= n ? this : sublist(length - n);
}
