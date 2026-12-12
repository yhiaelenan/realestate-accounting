import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../data/treasury_models.dart';
import '../data/treasury_repository.dart';

class TreasuryState extends Equatable {
  final bool loading;
  final List<Account> accounts;
  final List<LedgerEntry> ledger;
  final String? accountId; // null = كل الخزن
  final String? error;

  const TreasuryState({
    this.loading = true,
    this.accounts = const [],
    this.ledger = const [],
    this.accountId,
    this.error,
  });

  num get totalBalance => accounts.where((a) => a.isActive).fold<num>(0, (s, a) => s + a.balance);
  List<Account> get activeAccounts => accounts.where((a) => a.isActive).toList();

  String accountName(String? id) =>
      accounts.where((a) => a.id == id).map((a) => a.name).firstOrNull ?? '';

  /// في "الكل" منخبيش نسختين من نفس التحويل
  List<LedgerEntry> get visibleLedger =>
      accountId == null ? ledger.where((e) => e.kind != 'transfer_in').toList() : ledger;

  TreasuryState copyWith({
    bool? loading,
    List<Account>? accounts,
    List<LedgerEntry>? ledger,
    String? Function()? accountId,
    String? error,
  }) =>
      TreasuryState(
        loading: loading ?? this.loading,
        accounts: accounts ?? this.accounts,
        ledger: ledger ?? this.ledger,
        accountId: accountId != null ? accountId() : this.accountId,
        error: error,
      );

  @override
  List<Object?> get props => [loading, accounts, ledger, accountId, error];
}

class TreasuryCubit extends Cubit<TreasuryState> {
  final TreasuryRepository repo;
  TreasuryCubit(this.repo) : super(const TreasuryState());

  Future<void> load() async {
    emit(state.copyWith(loading: true));
    try {
      final r = await Future.wait([repo.fetchAccounts(), repo.fetchLedger(accountId: state.accountId)]);
      emit(state.copyWith(
        loading: false,
        accounts: r[0] as List<Account>,
        ledger: r[1] as List<LedgerEntry>,
      ));
    } catch (e) {
      emit(state.copyWith(loading: false, error: friendlyError(e)));
    }
  }

  Future<void> selectAccount(String? id) async {
    emit(state.copyWith(accountId: () => id, ledger: const []));
    await load();
  }

  Future<String?> _run(Future<void> Function() action) async {
    try {
      await action();
      await load();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> createTxn(Map<String, dynamic> d) => _run(() => repo.createTxn(d));
  Future<String?> updateTxn(String id, Map<String, dynamic> d) => _run(() => repo.updateTxn(id, d));
  Future<String?> deleteTxn(String id) => _run(() => repo.deleteTxn(id));
  Future<String?> createAccount(Map<String, dynamic> d) => _run(() => repo.createAccount(d));
  Future<String?> updateAccount(String id, Map<String, dynamic> d) => _run(() => repo.updateAccount(id, d));
}
