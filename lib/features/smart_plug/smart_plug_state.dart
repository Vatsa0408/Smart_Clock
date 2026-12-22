part of 'smart_plug_bloc.dart';

final class SmartPlugState extends Equatable {
  const SmartPlugState({this.plugs = const [], this.loading = false, this.scanning = false, this.error});
  final List<Plug> plugs;
  final bool loading, scanning;
  final String? error;

  SmartPlugState copyWith({List<Plug>? plugs, bool? loading, bool? scanning, String? Function()? error}) =>
      SmartPlugState(
        plugs: plugs ?? this.plugs,
        loading: loading ?? this.loading,
        scanning: scanning ?? this.scanning,
        error: error != null ? error() : this.error,
      );

  SmartPlugState withPlug(String id, Plug Function(Plug) f) =>
      copyWith(plugs: [for (final p in plugs) p.id == id ? f(p) : p]);

  @override
  List<Object?> get props => [plugs, loading, scanning, error];
}
