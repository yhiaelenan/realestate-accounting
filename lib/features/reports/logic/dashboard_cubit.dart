import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../data/reports_models.dart';
import '../data/reports_repository.dart';

class DashboardState extends Equatable {
  final bool loading;
  final DashboardSummary? summary;
  final String? error;
  const DashboardState({this.loading = true, this.summary, this.error});
  @override
  List<Object?> get props => [loading, summary, error];
}

class DashboardCubit extends Cubit<DashboardState> {
  final ReportsRepository repo;
  DashboardCubit(this.repo) : super(const DashboardState());

  Future<void> load() async {
    emit(DashboardState(loading: true, summary: state.summary));
    try {
      emit(DashboardState(loading: false, summary: await repo.fetchDashboard()));
    } catch (e) {
      emit(DashboardState(loading: false, summary: state.summary, error: friendlyError(e)));
    }
  }
}
