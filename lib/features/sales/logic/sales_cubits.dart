import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../../../core/list_state.dart';
import '../data/sales_models.dart';
import '../data/sales_repository.dart';

/// بيشغّل العملية، ويحدّث، ويرجّع رسالة الخطأ أو null لو نجحت
Future<String?> runAndReload(Future<void> Function() action, Future<void> Function() reload) async {
  try {
    await action();
    await reload();
    return null;
  } catch (e) {
    return friendlyError(e);
  }
}

// ---------------------------------------------------------------- قايمة العملاء
class CustomersCubit extends Cubit<ListState<Customer>> {
  final SalesRepository repo;
  CustomersCubit(this.repo) : super(const ListState());

  Future<void> load() async {
    emit(state.copyWith(loading: true));
    try {
      emit(ListState(loading: false, items: await repo.fetchCustomers()));
    } catch (e) {
      emit(state.copyWith(loading: false, error: friendlyError(e)));
    }
  }

  Future<String?> create(Map<String, dynamic> d) => runAndReload(() => repo.createCustomer(d), load);
}

// ---------------------------------------------------------------- ملف العميل
class CustomerState extends Equatable {
  final bool loading;
  final Customer? customer;
  final List<Contract> contracts;
  final String? error;
  const CustomerState({this.loading = true, this.customer, this.contracts = const [], this.error});
  @override
  List<Object?> get props => [loading, customer, contracts, error];
}

class CustomerCubit extends Cubit<CustomerState> {
  final SalesRepository repo;
  final String customerId;
  CustomerCubit(this.repo, this.customerId) : super(const CustomerState());

  Future<void> load() async {
    emit(CustomerState(loading: true, customer: state.customer, contracts: state.contracts));
    try {
      final r = await Future.wait([repo.fetchCustomer(customerId), repo.fetchContracts(customerId)]);
      emit(CustomerState(loading: false, customer: r[0] as Customer, contracts: r[1] as List<Contract>));
    } catch (e) {
      emit(CustomerState(loading: false, customer: state.customer, contracts: state.contracts, error: friendlyError(e)));
    }
  }

  Future<String?> update(Map<String, dynamic> d) => runAndReload(() => repo.updateCustomer(customerId, d), load);
  Future<String?> delete() async {
    try {
      await repo.deleteCustomer(customerId);
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> createContract(Map<String, dynamic> d) =>
      runAndReload(() => repo.createContract({...d, 'customer_id': customerId}), load);
}

// ---------------------------------------------------------------- العقد
class ContractState extends Equatable {
  final bool loading;
  final Contract? contract;
  final List<Installment> installments;
  final List<Payment> payments;
  final String? error;
  const ContractState({
    this.loading = true,
    this.contract,
    this.installments = const [],
    this.payments = const [],
    this.error,
  });
  @override
  List<Object?> get props => [loading, contract, installments, payments, error];
}

class ContractCubit extends Cubit<ContractState> {
  final SalesRepository repo;
  final String contractId;
  ContractCubit(this.repo, this.contractId) : super(const ContractState());

  Future<void> load() async {
    emit(ContractState(loading: true, contract: state.contract, installments: state.installments, payments: state.payments));
    try {
      final r = await Future.wait([
        repo.fetchContract(contractId),
        repo.fetchInstallments(contractId),
        repo.fetchPayments(contractId),
      ]);
      emit(ContractState(
        loading: false,
        contract: r[0] as Contract,
        installments: r[1] as List<Installment>,
        payments: r[2] as List<Payment>,
      ));
    } catch (e) {
      emit(ContractState(
        loading: false,
        contract: state.contract,
        installments: state.installments,
        payments: state.payments,
        error: friendlyError(e),
      ));
    }
  }

  Future<String?> update(Map<String, dynamic> d) => runAndReload(() => repo.updateContract(contractId, d), load);
  Future<String?> collect(Map<String, dynamic> d) => runAndReload(() => repo.createPayment(d), load);
  Future<String?> deletePayment(String id) => runAndReload(() => repo.deletePayment(id), load);
  Future<String?> delete() async {
    try {
      await repo.deleteContract(contractId);
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }
}
