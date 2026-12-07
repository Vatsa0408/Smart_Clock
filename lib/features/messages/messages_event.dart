part of 'messages_bloc.dart';

sealed class MessagesEvent {
  const MessagesEvent();
}

final class MessagesStarted extends MessagesEvent {
  const MessagesStarted();
}

/// Empty url removes the topic.
final class MessagesConfigSaved extends MessagesEvent {
  const MessagesConfigSaved(this.url, this.token);
  final String url;
  final String? token;
}

final class MessageDismissed extends MessagesEvent {
  const MessageDismissed(this.id);
  final String id;
}

final class MessagesNightChanged extends MessagesEvent {
  const MessagesNightChanged(this.night);
  final bool night;
}
