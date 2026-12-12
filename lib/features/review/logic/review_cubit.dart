import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../../projects/data/project.dart';
import '../../projects/data/projects_repository.dart';
import '../../projects/data/unit.dart';
import '../../sales/data/sales_models.dart';
import '../../sales/data/sales_repository.dart';
import '../../treasury/data/treasury_models.dart';
import '../../treasury/data/treasury_repository.dart';

class ReviewState extends Equatable {
  final bool loading;
  final List<Project> projects;
  final List<Unit> units;
  final List<Customer> customers;
  final List<Contract> contracts;
  final List<Payment> payments;
  final List<Txn> txns;
  final String? error;

  const ReviewState({
    this.loading = true,
    this.projects = const [],
    this.units = const [],
    this.customers = const [],
    this.contracts = const [],
    this.payments = const [],
    this.txns = const [],
    this.error,
  });

  int get total => projects.length + units.length + customers.length + contracts.length + payments.length + txns.length;

  ReviewState copyWith({bool? loading, String? error}) => ReviewState(
        loading: loading ?? this.loading,
        projects: projects,
        units: units,
        customers: customers,
        contracts: contracts,
        payments: payments,
        txns: txns,
        error: error,
      );

  @override
  List<Object?> get props => [loading, projects, units, customers, contracts, payments, txns, error];
}

class ReviewCubit extends Cubit<ReviewState> {
  final ProjectsRepository projectsRepo;
  final SalesRepository salesRepo;
  final TreasuryRepository treasuryRepo;
  ReviewCubit(this.projectsRepo, this.salesRepo, this.treasuryRepo) : super(const ReviewState());

  Future<void> load() async {
    emit(state.copyWith(loading: true));
    try {
      final r = await Future.wait([
        projectsRepo.fetchPendingProjects(),
        projectsRepo.fetchPendingUnits(),
        salesRepo.fetchPendingCustomers(),
        salesRepo.fetchPendingContracts(),
        salesRepo.fetchPendingPayments(),
        treasuryRepo.fetchPendingTxns(),
      ]);
      emit(ReviewState(
        loading: false,
        projects: r[0] as List<Project>,
        units: r[1] as List<Unit>,
        customers: r[2] as List<Customer>,
        contracts: r[3] as List<Contract>,
        payments: r[4] as List<Payment>,
        txns: r[5] as List<Txn>,
      ));
    } catch (e) {
      emit(state.copyWith(loading: false, error: friendlyError(e)));
    }
  }

  /// table = projects | units | customers | contracts | payments | transactions
  Future<String?> decide(String table, String id, {required bool approve, String? reason}) async {
    try {
      if (table == 'transactions') {
        await treasuryRepo.setReview(id, approve: approve, reason: reason);
      } else if (table == 'projects' || table == 'units') {
        await projectsRepo.setReview(table, id, approve: approve, reason: reason);
      } else {
        await salesRepo.setReview(table, id, approve: approve, reason: reason);
      }
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }
}
