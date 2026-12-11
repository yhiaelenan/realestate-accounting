import 'package:equatable/equatable.dart';

/// حالة عامة لأي شاشة فيها قايمة بتتحمّل من قاعدة البيانات.
/// لو حصل خطأ في التحديث والقايمة موجودة، بتفضل ظاهرة ومبتختفيش.
class ListState<T> extends Equatable {
  final bool loading;
  final List<T> items;
  final String? error;

  const ListState({this.loading = true, this.items = const [], this.error});

  bool get hasData => !loading || items.isNotEmpty;

  ListState<T> copyWith({bool? loading, List<T>? items, String? error}) =>
      ListState<T>(
        loading: loading ?? this.loading,
        items: items ?? this.items,
        error: error,
      );

  @override
  List<Object?> get props => [loading, items, error];
}
