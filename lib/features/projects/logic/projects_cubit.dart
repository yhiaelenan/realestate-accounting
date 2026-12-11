import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../../../core/list_state.dart';
import '../data/project.dart';
import '../data/projects_repository.dart';

class ProjectsCubit extends Cubit<ListState<Project>> {
  final ProjectsRepository _repo;
  ProjectsCubit(this._repo) : super(const ListState());

  Future<void> load() async {
    emit(state.copyWith(loading: true));
    try {
      emit(ListState(loading: false, items: await _repo.fetchProjects()));
    } catch (e) {
      emit(state.copyWith(loading: false, error: friendlyError(e)));
    }
  }

  /// بترجع null لو العملية نجحت، أو رسالة الخطأ
  Future<String?> create(Map<String, dynamic> data) =>
      _run(() => _repo.createProject(data));

  Future<String?> update(String id, Map<String, dynamic> data) =>
      _run(() => _repo.updateProject(id, data));

  Future<String?> delete(String id) => _run(() => _repo.deleteProject(id));

  Future<String?> _run(Future<void> Function() action) async {
    try {
      await action();
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }
}
