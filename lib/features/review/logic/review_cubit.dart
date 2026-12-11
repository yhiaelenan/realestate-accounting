import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../../projects/data/project.dart';
import '../../projects/data/projects_repository.dart';
import '../../projects/data/unit.dart';

class ReviewState extends Equatable {
  final bool loading;
  final List<Project> projects;
  final List<Unit> units;
  final String? error;

  const ReviewState({
    this.loading = true,
    this.projects = const [],
    this.units = const [],
    this.error,
  });

  int get total => projects.length + units.length;

  @override
  List<Object?> get props => [loading, projects, units, error];
}

class ReviewCubit extends Cubit<ReviewState> {
  final ProjectsRepository _repo;
  ReviewCubit(this._repo) : super(const ReviewState());

  Future<void> load() async {
    emit(ReviewState(
        loading: true, projects: state.projects, units: state.units));
    try {
      final results = await Future.wait([
        _repo.fetchPendingProjects(),
        _repo.fetchPendingUnits(),
      ]);
      emit(ReviewState(
        loading: false,
        projects: results[0] as List<Project>,
        units: results[1] as List<Unit>,
      ));
    } catch (e) {
      emit(ReviewState(
        loading: false,
        projects: state.projects,
        units: state.units,
        error: friendlyError(e),
      ));
    }
  }

  /// table = 'projects' | 'units'
  Future<String?> decide(
    String table,
    String id, {
    required bool approve,
    String? reason,
  }) async {
    try {
      await _repo.setReview(table, id, approve: approve, reason: reason);
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }
}
