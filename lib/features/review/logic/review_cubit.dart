import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../../parties/data/parties_repository.dart';
import '../../parties/data/party_models.dart';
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
  final List<Party> parties;
  final List<Claim> claims;
  final String? error;

  const ReviewState({
    this.loading = true,
    this.projects = const [],
    this.units = const [],
    this.customers = const [],
    this.contracts = const [],
    this.payments = const [],
    this.txns = const [],
    this.parties = const [],
    this.claims = const [],
    this.error,
  });

  int get total => projects.length + units.length + customers.length + contracts.length + payments.length + txns.length + parties.length + claims.length;

  ReviewState copyWith({bool? loading, String? error}) => ReviewState(
        loading: loading ?? this.loading,
        projects: projects,
        units: units,
        customers: customers,
        contracts: contracts,
        payments: payments,
        txns: txns,
        parties: parties,
        claims: claims,
        error: error,
      );

  @override
  List<Object?> get props => [loading, projects, units, customers, contracts, payments, txns, parties, claims, error];
}

class ReviewCubit extends Cubit<ReviewState> {
  final ProjectsRepository projectsRepo;
  final SalesRepository salesRepo;
  final TreasuryRepository treasuryRepo;
  final PartiesRepository partiesRepo;
  ReviewCubit(this.projectsRepo, this.salesRepo, this.treasuryRepo, this.partiesRepo) : super(const ReviewState());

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
        partiesRepo.fetchPendingParties(),
        partiesRepo.fetchPendingClaims(),
      ]);
      emit(ReviewState(
        loading: false,
        projects: r[0] as List<Project>,
        units: r[1] as List<Unit>,
        customers: r[2] as List<Customer>,
        contracts: r[3] as List<Contract>,
        payments: r[4] as List<Payment>,
        txns: r[5] as List<Txn>,
        parties: r[6] as List<Party>,
        claims: r[7] as List<Claim>,
      ));
    } catch (e) {
      emit(state.copyWith(loading: false, error: friendlyError(e)));
    }
  }

  /// table = projects | units | customers | contracts | payments | transactions
  Future<String?> decide(String table, String id, {required bool approve, String? reason}) async {
    try {
      if (table == 'parties' || table == 'claims') {
        await partiesRepo.setReview(table, id, approve: approve, reason: reason);
      } else if (table == 'transactions') {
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
