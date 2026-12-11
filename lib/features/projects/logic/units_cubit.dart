import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../../../core/list_state.dart';
import '../data/projects_repository.dart';
import '../data/unit.dart';

class UnitsCubit extends Cubit<ListState<Unit>> {
  final ProjectsRepository _repo;
  final String projectId;
  UnitsCubit(this._repo, this.projectId) : super(const ListState());

  Future<void> load() async {
    emit(state.copyWith(loading: true));
    try {
      emit(ListState(loading: false, items: await _repo.fetchUnits(projectId)));
    } catch (e) {
      emit(state.copyWith(loading: false, error: friendlyError(e)));
    }
  }

  Future<String?> create(Map<String, dynamic> data) =>
      _run(() => _repo.createUnit({...data, 'project_id': projectId}));

  Future<String?> update(String id, Map<String, dynamic> data) =>
      _run(() => _repo.updateUnit(id, data));

  Future<String?> delete(String id) => _run(() => _repo.deleteUnit(id));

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
