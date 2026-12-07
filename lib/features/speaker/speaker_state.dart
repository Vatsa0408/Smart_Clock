part of 'speaker_bloc.dart';

enum SpeakerConnection { searching, connected, offline }

final class SpeakerState extends Equatable {
  const SpeakerState({
    this.connection = SpeakerConnection.searching,
    this.host,
    this.name,
    this.status = const SpeakerStatus(),
  });

  final SpeakerConnection connection;
  final String? host, name;
  final SpeakerStatus status;

  SpeakerState copyWith({SpeakerConnection? connection, String? host, String? name, SpeakerStatus? status}) =>
      SpeakerState(
        connection: connection ?? this.connection,
        host: host ?? this.host,
        name: name ?? this.name,
        status: status ?? this.status,
      );

  @override
  List<Object?> get props => [connection, host, name, status];
}
