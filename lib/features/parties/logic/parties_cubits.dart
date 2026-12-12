import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../../../core/list_state.dart';
import '../../sales/logic/sales_cubits.dart' show runAndReload;
import '../../treasury/data/treasury_repository.dart';
import '../data/parties_repository.dart';
import '../data/party_models.dart';

class PartiesCubit extends Cubit<ListState<Party>> {
  final PartiesRepository repo;
  PartiesCubit(this.repo) : super(const ListState());

  Future<void> load() async {
    emit(state.copyWith(loading: true));
    try {
      emit(ListState(loading: false, items: await repo.fetchParties()));
    } catch (e) {
      emit(state.copyWith(loading: false, error: friendlyError(e)));
    }
  }

  Future<String?> create(Map<String, dynamic> d) => runAndReload(() => repo.createParty(d), load);
}

class PartyState extends Equatable {
  final bool loading;
  final Party? party;
  final List<Claim> claims;
  final List<PartyPayment> payments;
  final String? error;

  const PartyState({this.loading = true, this.party, this.claims = const [], this.payments = const [], this.error});

  PartyState copyWith({bool? loading, String? error}) =>
      PartyState(loading: loading ?? this.loading, party: party, claims: claims, payments: payments, error: error);

  @override
  List<Object?> get props => [loading, party, claims, payments, error];
}

class PartyCubit extends Cubit<PartyState> {
  final PartiesRepository repo;
  final TreasuryRepository treasury;
  final String partyId;
  PartyCubit(this.repo, this.treasury, this.partyId) : super(const PartyState());

  Future<void> load() async {
    emit(state.copyWith(loading: true));
    try {
      final r = await Future.wait([repo.fetchParty(partyId), repo.fetchClaims(partyId), repo.fetchPayments(partyId)]);
      emit(PartyState(
        loading: false,
        party: r[0] as Party,
        claims: r[1] as List<Claim>,
        payments: r[2] as List<PartyPayment>,
      ));
    } catch (e) {
      emit(state.copyWith(loading: false, error: friendlyError(e)));
    }
  }

  Future<String?> update(Map<String, dynamic> d) => runAndReload(() => repo.updateParty(partyId, d), load);

  Future<String?> delete() async {
    try {
      await repo.deleteParty(partyId);
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> createClaim(Map<String, dynamic> d) =>
      runAndReload(() => repo.createClaim({...d, 'party_id': partyId}), load);
  Future<String?> updateClaim(String id, Map<String, dynamic> d) => runAndReload(() => repo.updateClaim(id, d), load);
  Future<String?> deleteClaim(String id) => runAndReload(() => repo.deleteClaim(id), load);

  /// الدفعة بتتسجل كمصروف في الخزنة
  Future<String?> pay(Map<String, dynamic> d) {
    final kind = state.party?.kind ?? PartyKind.contractor;
    return runAndReload(
      () => treasury.createTxn({...d, 'kind': 'expense', 'party_id': partyId, 'category': kind.plural}),
      load,
    );
  }

  Future<String?> deletePayment(String id) => runAndReload(() => treasury.deleteTxn(id), load);
}
