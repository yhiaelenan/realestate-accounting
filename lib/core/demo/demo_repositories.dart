// وضع تجريبي: بيانات أمثلة في الذاكرة من غير Supabase.
// بيتشغّل بـ --dart-define=DEMO=true (و DEMO_ROLE=entry أو reviewer)
// وبيطبّق نفس قواعد المراجعة اللي في قاعدة البيانات علشان التجربة تبقى حقيقية.
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/data/user_profile.dart';
import '../../features/parties/data/parties_repository.dart';
import '../../features/parties/data/party_models.dart';
import '../../features/projects/data/project.dart';
import '../../features/reports/data/reports_models.dart';
import '../../features/reports/data/reports_repository.dart';
import '../../features/projects/data/projects_repository.dart';
import '../../features/projects/data/unit.dart';
import '../../features/sales/data/sales_models.dart';
import '../../features/sales/data/sales_repository.dart';
import '../../features/treasury/data/treasury_models.dart';
import '../../features/treasury/data/treasury_repository.dart';
import '../errors.dart';

const _users = {
  'u-ahmed': 'أحمد (مدخل)',
  'u-mohamed': 'محمد (مدخل)',
  'u-reviewer': 'أ. محمود (مراجع)',
};

/// مين داخل دلوقتي في الوضع التجريبي (مشتركة بين الدخول والبيانات)
class DemoSession {
  String? userId;
  bool get isReviewer => userId == 'u-reviewer';
}

/// إيميلات الدخول التجريبية اللي بتستخدمها أزرار شاشة الدخول
const demoEmails = {
  'reviewer': 'reviewer@demo',
  'ahmed': 'ahmed@demo',
  'mohamed': 'mohamed@demo',
};

class DemoAuthRepository implements AuthRepository {
  final DemoSession session;
  DemoAuthRepository(this.session);

  @override
  bool get hasSession => session.userId != null;

  @override
  Future<void> signIn({required String email, required String password}) async {
    await Future.delayed(const Duration(milliseconds: 300));
    final key = demoEmails.entries
        .firstWhere((e) => e.value == email.trim(),
            orElse: () => const MapEntry('', ''))
        .key;
    if (key.isEmpty) {
      throw const NotAllowedException('في الوضع التجريبي ادخل من الأزرار تحت');
    }
    session.userId = 'u-$key';
  }

  @override
  Future<void> signOut() async => session.userId = null;

  @override
  Future<UserProfile> fetchProfile() async => UserProfile(
        id: session.userId!,
        fullName: _users[session.userId]!,
        role: session.isReviewer ? 'reviewer' : 'entry',
      );
}

class DemoProjectsRepository implements ProjectsRepository {
  final DemoSession session;
  int _seq = 100;

  DemoProjectsRepository(this.session);

  String get me => session.userId ?? '';
  bool get isReviewer => session.isReviewer;

  final List<Map<String, dynamic>> _projects = [
    {'id': 'p1', 'name': 'برج النيل', 'location': 'دمياط الجديدة • الحي الأول', 'status': 'approved', 'created_by': 'u-ahmed'},
    {'id': 'p2', 'name': 'كمبوند الياسمين', 'location': 'رأس البر • طريق الكورنيش', 'status': 'approved', 'created_by': 'u-reviewer'},
    {'id': 'p3', 'name': 'عمارة الشهداء', 'location': 'دمياط • شارع الشهداء', 'status': 'pending', 'created_by': 'u-mohamed'},
    {'id': 'p4', 'name': 'برج السلام', 'location': 'دمياط الجديدة', 'status': 'rejected', 'created_by': 'u-ahmed', 'reject_reason': 'العنوان ناقص ورقم القطعة'},
  ];

  final List<Map<String, dynamic>> _units = [
    {'id': 'x1', 'project_id': 'p1', 'building': '1', 'floor': '4', 'unit_number': '12', 'unit_type': 'شقة', 'area': 120, 'price': 1250000, 'sale_state': 'sold', 'status': 'approved', 'created_by': 'u-ahmed'},
    {'id': 'x2', 'project_id': 'p1', 'building': '1', 'floor': '4', 'unit_number': '14', 'unit_type': 'شقة', 'area': 135, 'price': 1400000, 'sale_state': 'reserved', 'status': 'approved', 'created_by': 'u-ahmed'},
    {'id': 'x3', 'project_id': 'p1', 'building': '1', 'floor': 'أرضي', 'unit_number': '2', 'unit_type': 'محل', 'area': 60, 'price': 2100000, 'sale_state': 'available', 'status': 'approved', 'created_by': 'u-mohamed'},
    {'id': 'x4', 'project_id': 'p1', 'building': '2', 'floor': '6', 'unit_number': '21', 'unit_type': 'شقة', 'area': 120, 'price': 1280000, 'sale_state': 'available', 'status': 'pending', 'created_by': 'u-ahmed'},
    {'id': 'x5', 'project_id': 'p2', 'building': null, 'floor': null, 'unit_number': '3', 'unit_type': 'فيلا', 'area': 320, 'price': 7500000, 'sale_state': 'sold', 'status': 'approved', 'created_by': 'u-reviewer'},
  ];

  Map<String, dynamic> _withJoins(Map<String, dynamic> row) {
    final out = {...row, 'creator': {'full_name': _users[row['created_by']]}};
    if (row.containsKey('project_id')) {
      final p = _projects.where((p) => p['id'] == row['project_id']);
      out['project'] = p.isEmpty ? null : {'name': p.first['name']};
    }
    return out;
  }

  Future<void> _delay() => Future.delayed(const Duration(milliseconds: 250));

  // نفس منطق enforce_review في قاعدة البيانات
  Map<String, dynamic> _onInsert(Map<String, dynamic> data) => {
        ...data,
        'id': 'n${_seq++}',
        'created_by': me,
        'status': isReviewer ? 'approved' : 'pending',
        'reject_reason': null,
      };

  void _onUpdate(List<Map<String, dynamic>> table, String id, Map<String, dynamic> data) {
    final row = table.firstWhere((r) => r['id'] == id);
    if (!isReviewer) {
      if (row['created_by'] != me || row['status'] == 'approved') {
        throw const NotAllowedException('مش مسموح لك تعدّل البيانات دي');
      }
      row.addAll(data);
      row['status'] = 'pending';
      row['reject_reason'] = null;
      return;
    }
    row.addAll(data);
    if (row['status'] != 'rejected') row['reject_reason'] = null;
  }

  void _onDelete(List<Map<String, dynamic>> table, String id) {
    final row = table.firstWhere((r) => r['id'] == id);
    final allowed = row['status'] != 'approved' && (isReviewer || row['created_by'] == me);
    if (!allowed) {
      throw const NotAllowedException('مينفعش تمسح بيانات معتمدة أو بيانات حد تاني');
    }
    table.remove(row);
  }

  @override
  Future<List<Project>> fetchProjects() async {
    await _delay();
    return _projects.reversed.map(_withJoins).map(Project.fromMap).toList();
  }

  @override
  Future<void> createProject(Map<String, dynamic> data) async {
    await _delay();
    _projects.add(_onInsert(data));
  }

  @override
  Future<void> updateProject(String id, Map<String, dynamic> data) async {
    await _delay();
    _onUpdate(_projects, id, data);
  }

  @override
  Future<void> deleteProject(String id) async {
    await _delay();
    if (_units.any((u) => u['project_id'] == id)) {
      throw const NotAllowedException('مينفعش، فيه وحدات مرتبطة بالمشروع');
    }
    _onDelete(_projects, id);
  }

  @override
  Future<List<Unit>> fetchUnits(String projectId) async {
    await _delay();
    return _units
        .where((u) => u['project_id'] == projectId)
        .map(_withJoins)
        .map(Unit.fromMap)
        .toList();
  }

  @override
  Future<void> createUnit(Map<String, dynamic> data) async {
    await _delay();
    final dup = _units.any((u) =>
        u['project_id'] == data['project_id'] &&
        (u['building'] ?? '') == (data['building'] ?? '') &&
        u['unit_number'] == data['unit_number']);
    if (dup) throw const NotAllowedException('الوحدة دي متسجلة قبل كده');
    _units.add(_onInsert(data));
  }

  @override
  Future<void> updateUnit(String id, Map<String, dynamic> data) async {
    await _delay();
    _onUpdate(_units, id, data);
  }

  @override
  Future<void> deleteUnit(String id) async {
    await _delay();
    _onDelete(_units, id);
  }

  @override
  Future<List<Project>> fetchPendingProjects() async {
    await _delay();
    return _projects
        .where((p) => p['status'] == 'pending')
        .map(_withJoins)
        .map(Project.fromMap)
        .toList();
  }

  @override
  Future<List<Unit>> fetchPendingUnits() async {
    await _delay();
    return _units
        .where((u) => u['status'] == 'pending')
        .map(_withJoins)
        .map(Unit.fromMap)
        .toList();
  }

  @override
  Future<void> setReview(String table, String id,
      {required bool approve, String? reason}) async {
    await _delay();
    if (!isReviewer) throw const NotAllowedException('المراجعة للمراجع بس');
    final rows = table == 'projects' ? _projects : _units;
    final row = rows.firstWhere((r) => r['id'] == id);
    row['status'] = approve ? 'approved' : 'rejected';
    row['reject_reason'] = approve ? null : reason;
  }
}

// =====================================================================
// المبيعات في الوضع التجريبي (نفس قواعد 002_phase2_sales.sql)
// =====================================================================
class DemoSalesRepository implements SalesRepository {
  final DemoSession session;
  final DemoProjectsRepository projects;
  DemoSalesRepository(this.session, this.projects);

  String get me => session.userId ?? '';
  bool get isReviewer => session.isReviewer;
  int _seq = 500;
  int _receipt = 1;

  final List<Map<String, dynamic>> _customers = [
    {'id': 'c1', 'full_name': 'محمد السيد', 'phone': '0100 123 4567', 'status': 'approved', 'created_by': 'u-ahmed'},
    {'id': 'c2', 'full_name': 'سارة عبد الله', 'phone': '0112 555 7788', 'status': 'approved', 'created_by': 'u-mohamed'},
    {'id': 'c3', 'full_name': 'كريم فؤاد', 'phone': '0122 987 6543', 'status': 'pending', 'created_by': 'u-ahmed'},
  ];
  final List<Map<String, dynamic>> _contracts = [];
  final List<Map<String, dynamic>> _installments = [];
  final List<Map<String, dynamic>> _payments = [];
  bool _seeded = false;

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  // عقود جاهزة: محمد اشترى شقة 12، وسارة اشترت الفيلا
  void _seed() {
    if (_seeded) return;
    _seeded = true;
    final t = _today;
    _contracts.addAll([
      {'id': 'k1', 'customer_id': 'c1', 'unit_id': 'x1', 'contract_date': dbDate(DateTime(t.year, t.month - 7, 1)), 'total_price': 1250000, 'down_payment': 250000, 'installments_count': 25, 'frequency': 'monthly', 'first_due_date': dbDate(DateTime(t.year, t.month - 6, 1)), 'status': 'approved', 'created_by': 'u-ahmed'},
      {'id': 'k2', 'customer_id': 'c2', 'unit_id': 'x5', 'contract_date': dbDate(DateTime(t.year, t.month - 2, 15)), 'total_price': 7500000, 'down_payment': 1500000, 'installments_count': 8, 'frequency': 'quarterly', 'first_due_date': dbDate(DateTime(t.year, t.month + 1, 15)), 'status': 'approved', 'created_by': 'u-mohamed'},
    ]);
    for (final c in _contracts) {
      _generate(c);
    }
    // محمد دفع المقدم و5 أقساط، والسادس متأخر
    for (final i in _installments.where((i) => i['contract_id'] == 'k1' && (i['seq'] as int) <= 5)) {
      _payments.add({'id': 'pay${_seq++}', 'receipt_no': _receipt++, 'installment_id': i['id'], 'amount': i['amount'], 'paid_on': i['due_date'], 'method': 'cash', 'status': 'approved', 'created_by': 'u-ahmed'});
    }
    final s0 = _installments.firstWhere((i) => i['contract_id'] == 'k2' && i['seq'] == 0);
    _payments.add({'id': 'pay${_seq++}', 'receipt_no': _receipt++, 'installment_id': s0['id'], 'amount': 1500000, 'paid_on': s0['due_date'], 'method': 'cheque', 'status': 'approved', 'created_by': 'u-mohamed'});
  }

  void _generate(Map<String, dynamic> c) {
    if (_installments.any((i) => i['contract_id'] == c['id'])) return;
    final total = (c['total_price'] as num) * 100;
    final down = (c['down_payment'] as num) * 100;
    final n = c['installments_count'] as int;
    final first = DateTime.parse(c['first_due_date'] as String);
    final step = PayFrequency.fromDb(c['frequency']).months;
    if (down > 0) {
      _installments.add({'id': 'i${_seq++}', 'contract_id': c['id'], 'seq': 0, 'due_date': c['contract_date'], 'amount': down / 100});
    }
    if (n == 0) return;
    final rest = (total - down).round();
    final base = rest ~/ n;
    for (var k = 1; k <= n; k++) {
      final d = DateTime(first.year, first.month + step * (k - 1), 1);
      final day = first.day.clamp(1, DateTime(d.year, d.month + 1, 0).day);
      _installments.add({
        'id': 'i${_seq++}', 'contract_id': c['id'], 'seq': k,
        'due_date': dbDate(DateTime(d.year, d.month, day)),
        'amount': (k == n ? rest - base * (n - 1) : base) / 100,
      });
    }
  }

  Map<String, dynamic> _unit(String id) => projects._units.firstWhere((u) => u['id'] == id);

  Map<String, dynamic> _installmentView(Map<String, dynamic> i) {
    final pays = _payments.where((p) => p['installment_id'] == i['id']);
    final paid = pays.where((p) => p['status'] == 'approved').fold<num>(0, (s, p) => s + (p['amount'] as num));
    final pending = pays.where((p) => p['status'] == 'pending').fold<num>(0, (s, p) => s + (p['amount'] as num));
    final due = DateTime.parse(i['due_date'] as String);
    final amount = i['amount'] as num;
    final state = paid >= amount
        ? 'paid'
        : due.isBefore(_today)
            ? 'late'
            : paid > 0
                ? 'partial'
                : 'upcoming';
    return {...i, 'paid': paid, 'pending_amount': pending, 'pay_state': state};
  }

  Map<String, dynamic> _contractView(Map<String, dynamic> c) {
    final u = _unit(c['unit_id'] as String);
    final p = projects._projects.firstWhere((p) => p['id'] == u['project_id']);
    final inst = _installments.where((i) => i['contract_id'] == c['id']).map(_installmentView).toList();
    final paid = inst.fold<num>(0, (s, i) => s + (i['paid'] as num));
    final late = inst.where((i) => i['pay_state'] == 'late').fold<num>(0, (s, i) => s + (i['amount'] as num) - (i['paid'] as num));
    final next = inst.where((i) => i['pay_state'] != 'paid').map((i) => i['due_date'] as String).toList()..sort();
    final b = u['building'] as String?;
    return {
      ...c,
      'customer_name': _customers.firstWhere((x) => x['id'] == c['customer_id'])['full_name'],
      'unit_title': '${u['unit_type']} ${u['unit_number']}${(b ?? '').isEmpty ? '' : ' • عمارة $b'}',
      'project_name': p['name'],
      'paid': paid,
      'late_amount': late,
      'next_due_date': next.isEmpty ? null : next.first,
      'creator': {'full_name': _users[c['created_by']]},
    };
  }

  Map<String, dynamic> _customerView(Map<String, dynamic> c) {
    final mine = _contracts.where((k) => k['customer_id'] == c['id'] && k['status'] != 'rejected');
    return {
      ...c,
      'contracts_count': mine.length,
      'late_amount': mine.map(_contractView).fold<num>(0, (s, k) => s + (k['late_amount'] as num)),
      'creator': {'full_name': _users[c['created_by']]},
    };
  }

  Map<String, dynamic> _paymentView(Map<String, dynamic> p) {
    final i = _installments.firstWhere((i) => i['id'] == p['installment_id']);
    final c = _contracts.firstWhere((c) => c['id'] == i['contract_id']);
    final cu = _customers.firstWhere((x) => x['id'] == c['customer_id']);
    return {
      ...p,
      'creator': {'full_name': _users[p['created_by']]},
      'installment': {'seq': i['seq'], 'contract_id': c['id'], 'contract': {'id': c['id'], 'customer': {'full_name': cu['full_name']}}},
    };
  }

  Future<void> _delay() => Future.delayed(const Duration(milliseconds: 250));

  Map<String, dynamic> _insert(Map<String, dynamic> data) => {
        ...data,
        'id': 'n${_seq++}',
        'created_by': me,
        'status': isReviewer ? 'approved' : 'pending',
        'reject_reason': null,
      };

  void _checkCanEdit(Map<String, dynamic> row) {
    if (!isReviewer && (row['created_by'] != me || row['status'] == 'approved')) {
      throw const NotAllowedException('مش مسموح لك تعدّل البيانات دي');
    }
  }

  void _checkCanDelete(Map<String, dynamic> row) {
    if (row['status'] == 'approved' || row['cancelled_at'] != null || (!isReviewer && row['created_by'] != me)) {
      throw const NotAllowedException('مينفعش تمسح بيانات معتمدة أو بيانات حد تاني');
    }
  }

  // ---------------- العملاء ----------------
  @override
  Future<List<Customer>> fetchCustomers() async {
    _seed();
    await _delay();
    final list = _customers.map(_customerView).map(Customer.fromMap).toList()
      ..sort((a, b) => a.fullName.compareTo(b.fullName));
    return list;
  }

  @override
  Future<Customer> fetchCustomer(String id) async {
    _seed();
    await _delay();
    return Customer.fromMap(_customerView(_customers.firstWhere((c) => c['id'] == id)));
  }

  @override
  Future<void> createCustomer(Map<String, dynamic> data) async {
    await _delay();
    _customers.add(_insert(data));
  }

  @override
  Future<void> updateCustomer(String id, Map<String, dynamic> data) async {
    await _delay();
    final row = _customers.firstWhere((c) => c['id'] == id);
    _checkCanEdit(row);
    row.addAll(data);
    if (!isReviewer) {
      row['status'] = 'pending';
      row['reject_reason'] = null;
    }
  }

  @override
  Future<void> deleteCustomer(String id) async {
    await _delay();
    final row = _customers.firstWhere((c) => c['id'] == id);
    _checkCanDelete(row);
    if (_contracts.any((k) => k['customer_id'] == id)) {
      throw const NotAllowedException('مينفعش، فيه عقود مرتبطة بالعميل');
    }
    _customers.remove(row);
  }

  // ---------------- العقود ----------------
  @override
  Future<List<Contract>> fetchContracts(String customerId) async {
    _seed();
    await _delay();
    return _contracts.where((k) => k['customer_id'] == customerId).map(_contractView).map(Contract.fromMap).toList();
  }

  @override
  Future<Contract> fetchContract(String id) async {
    _seed();
    await _delay();
    return Contract.fromMap(_contractView(_contracts.firstWhere((k) => k['id'] == id)));
  }

  @override
  Future<List<AvailableUnit>> fetchAvailableUnits() async {
    await _delay();
    return projects._units
        .where((u) => u['status'] == 'approved' && u['sale_state'] == 'available')
        .map((u) => AvailableUnit.fromMap({
              ...u,
              'project': {'name': projects._projects.firstWhere((p) => p['id'] == u['project_id'])['name']},
            }))
        .toList();
  }

  void _validateContract(Map<String, dynamic> c) {
    final total = num.parse('${c['total_price']}');
    final down = num.parse('${c['down_payment']}');
    final n = int.parse('${c['installments_count']}');
    if (down > total) throw const NotAllowedException('المقدم أكبر من سعر البيع');
    if (n == 0 && down != total) throw const NotAllowedException('لو مفيش أقساط لازم المقدم يساوي السعر');
  }

  void _applyUnitState(Map<String, dynamic> c) {
    final u = _unit(c['unit_id'] as String);
    u['sale_state'] = switch (c['status']) {
      'approved' => 'sold',
      'rejected' => 'available',
      _ => 'reserved',
    };
    if (c['status'] == 'approved') _generate(c);
  }

  Map<String, dynamic> _normalize(Map<String, dynamic> data) => {
        ...data,
        if (data.containsKey('total_price')) 'total_price': num.parse('${data['total_price']}'),
        if (data.containsKey('down_payment')) 'down_payment': num.parse('${data['down_payment']}'),
        if (data.containsKey('installments_count')) 'installments_count': int.parse('${data['installments_count']}'),
      };

  @override
  Future<void> createContract(Map<String, dynamic> data) async {
    await _delay();
    final u = _unit(data['unit_id'] as String);
    if (u['status'] != 'approved') throw const NotAllowedException('الوحدة لسه متعتمدتش');
    if (u['sale_state'] != 'available') throw const NotAllowedException('الوحدة دي مش متاحة للبيع');
    _validateContract(data);
    final row = _insert(_normalize(data));
    if (row['status'] == 'approved' &&
        _customers.firstWhere((c) => c['id'] == row['customer_id'])['status'] != 'approved') {
      throw const NotAllowedException('اعتمد العميل الأول قبل العقد');
    }
    _contracts.add(row);
    _applyUnitState(row);
  }

  @override
  Future<void> updateContract(String id, Map<String, dynamic> data) async {
    await _delay();
    final row = _contracts.firstWhere((k) => k['id'] == id);
    _checkCanEdit(row);
    if (row['status'] == 'approved') throw const NotAllowedException('العقد معتمد ومينفعش أرقامه تتغير');
    final merged = {...row, ..._normalize(data)};
    _validateContract(merged);
    if (merged['unit_id'] != row['unit_id']) {
      final nu = _unit(merged['unit_id'] as String);
      if (nu['sale_state'] != 'available') throw const NotAllowedException('الوحدة دي مش متاحة للبيع');
      _unit(row['unit_id'] as String)['sale_state'] = 'available';
    }
    row.addAll(_normalize(data));
    if (!isReviewer) {
      row['status'] = 'pending';
      row['reject_reason'] = null;
    }
    _applyUnitState(row);
  }

  @override
  Future<void> deleteContract(String id) async {
    await _delay();
    final row = _contracts.firstWhere((k) => k['id'] == id);
    _checkCanDelete(row);
    _unit(row['unit_id'] as String)['sale_state'] = 'available';
    _contracts.remove(row);
  }

  @override
  Future<List<Installment>> fetchInstallments(String contractId) async {
    _seed();
    await _delay();
    final list = _installments.where((i) => i['contract_id'] == contractId).map(_installmentView).map(Installment.fromMap).toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    return list;
  }

  // ---------------- التحصيلات ----------------
  @override
  Future<List<Payment>> fetchPayments(String contractId) async {
    _seed();
    await _delay();
    final ids = _installments.where((i) => i['contract_id'] == contractId).map((i) => i['id']).toSet();
    final list = _payments.where((p) => ids.contains(p['installment_id'])).map(_paymentView).map(Payment.fromMap).toList()
      ..sort((a, b) => b.receiptNo.compareTo(a.receiptNo));
    return list;
  }

  @override
  Future<void> createPayment(Map<String, dynamic> data) async {
    await _delay();
    final i = _installments.firstWhere((i) => i['id'] == data['installment_id']);
    final c = _contracts.firstWhere((c) => c['id'] == i['contract_id']);
    if (c['status'] != 'approved') throw const NotAllowedException('العقد لسه متعتمدش');
    final amount = num.parse('${data['amount']}');
    final collected = _payments
        .where((p) => p['installment_id'] == i['id'] && p['status'] != 'rejected')
        .fold<num>(0, (s, p) => s + (p['amount'] as num));
    final left = (i['amount'] as num) - collected;
    if (amount > left) {
      throw NotAllowedException('المبلغ أكبر من الباقي من القسط (الباقي ${left.toStringAsFixed(2)})');
    }
    _payments.add({..._insert({...data, 'amount': amount}), 'receipt_no': _receipt++});
  }

  @override
  Future<void> deletePayment(String id) async {
    await _delay();
    final row = _payments.firstWhere((p) => p['id'] == id);
    _checkCanDelete(row);
    _payments.remove(row);
  }

  // ---------------- المراجعة ----------------
  @override
  Future<List<Customer>> fetchPendingCustomers() async {
    _seed();
    await _delay();
    return _customers.where((c) => c['status'] == 'pending').map(_customerView).map(Customer.fromMap).toList();
  }

  @override
  Future<List<Contract>> fetchPendingContracts() async {
    _seed();
    await _delay();
    return _contracts.where((c) => c['status'] == 'pending').map(_contractView).map(Contract.fromMap).toList();
  }

  @override
  Future<List<Payment>> fetchPendingPayments() async {
    _seed();
    await _delay();
    return _payments.where((p) => p['status'] == 'pending').map(_paymentView).map(Payment.fromMap).toList();
  }

  @override
  Future<void> setReview(String table, String id, {required bool approve, String? reason}) async {
    await _delay();
    if (!isReviewer) throw const NotAllowedException('المراجعة للمراجع بس');
    final rows = switch (table) {
      'customers' => _customers,
      'contracts' => _contracts,
      _ => _payments,
    };
    final row = rows.firstWhere((r) => r['id'] == id);
    if (table == 'contracts' && approve &&
        _customers.firstWhere((c) => c['id'] == row['customer_id'])['status'] != 'approved') {
      throw const NotAllowedException('اعتمد العميل الأول قبل العقد');
    }
    row['status'] = approve ? 'approved' : 'rejected';
    row['reject_reason'] = approve ? null : reason;
    if (table == 'contracts') _applyUnitState(row);
  }
}

class DemoTreasuryRepository implements TreasuryRepository {
  final DemoSession session;
  final DemoSalesRepository sales;
  DemoTreasuryRepository(this.session, this.sales);

  /// بيتربط من DemoPartiesRepository علشان أسماء المقاولين تظهر في الدفتر
  DemoPartiesRepository? parties;
  String? _partyName(Object? id) => id == null ? null : parties?._parties.where((p) => p['id'] == id).map((p) => p['name'] as String).firstOrNull;

  String get me => session.userId ?? '';
  bool get isReviewer => session.isReviewer;
  int _seq = 900;

  final List<Map<String, dynamic>> _accounts = [
    {'id': 'a1', 'name': 'الخزنة الرئيسية', 'kind': 'cash', 'opening_balance': 50000, 'is_active': true},
    {'id': 'a2', 'name': 'حساب البنك', 'kind': 'bank', 'opening_balance': 300000, 'is_active': true},
  ];
  final List<Map<String, dynamic>> _txns = [];
  bool _seeded = false;

  Future<void> _delay() => Future.delayed(const Duration(milliseconds: 250));

  String _ago(int days) => dbDate(DateTime.now().subtract(Duration(days: days)));

  void _seed() {
    if (_seeded) return;
    _seeded = true;
    sales._seed();
    _txns.addAll([
      {'id': 't1', 'kind': 'transfer', 'account_id': 'a1', 'to_account_id': 'a2', 'amount': 400000, 'txn_date': _ago(40), 'description': 'إيداع تحصيلات الشهر', 'status': 'approved', 'created_by': 'u-reviewer'},
      {'id': 't2', 'kind': 'expense', 'account_id': 'a2', 'amount': 185000, 'category': 'موردين', 'party_id': 'pt2', 'project_id': 'p2', 'txn_date': _ago(25), 'description': 'حديد تسليح - فاتورة 112', 'status': 'approved', 'created_by': 'u-mohamed'},
      {'id': 't7', 'kind': 'expense', 'account_id': 'a2', 'amount': 250000, 'category': 'مقاولين', 'party_id': 'pt1', 'project_id': 'p1', 'txn_date': _ago(18), 'description': 'تحت حساب مستخلص 3', 'status': 'approved', 'created_by': 'u-reviewer'},
      {'id': 't3', 'kind': 'expense', 'account_id': 'a1', 'amount': 18500, 'category': 'عمالة', 'project_id': 'p1', 'txn_date': _ago(12), 'description': 'يوميات عمال الأسبوع', 'status': 'approved', 'created_by': 'u-ahmed'},
      {'id': 't4', 'kind': 'income', 'account_id': 'a1', 'amount': 6000, 'category': 'إيجارات', 'txn_date': _ago(6), 'description': 'إيجار محل برج النيل', 'status': 'approved', 'created_by': 'u-ahmed'},
      {'id': 't5', 'kind': 'expense', 'account_id': 'a1', 'amount': 3200, 'category': 'كهرباء ومياه', 'txn_date': _ago(2), 'description': 'فاتورة كهرباء المكتب', 'status': 'pending', 'created_by': 'u-ahmed'},
      {'id': 't6', 'kind': 'expense', 'account_id': 'a1', 'amount': 15000, 'category': 'عمولات', 'project_id': 'p1', 'txn_date': _ago(1), 'description': 'عمولة سمسار شقة 12', 'status': 'rejected', 'reject_reason': 'محتاج صورة الإيصال ورقم السمسار', 'created_by': 'u-ahmed'},
    ]);
    for (final t in _txns) {
      t['created_at'] = t['txn_date'];
    }
  }

  // نفس ledger_view
  List<Map<String, dynamic>> _ledgerRows() {
    _seed();
    final out = <Map<String, dynamic>>[];
    for (final t in _txns) {
      final common = {
        'id': t['id'], 'source': 'transaction', 'amount': t['amount'], 'entry_date': t['txn_date'],
        'category': t['category'], 'description': t['description'], 'project_id': t['project_id'],
        'status': t['status'], 'created_by': t['created_by'], 'created_at': t['created_at'], 'reject_reason': t['reject_reason'],
      };
      out.add({...common, 'kind': t['kind'], 'account_id': t['account_id'], 'other_account_id': t['to_account_id'], 'party_name': _partyName(t['party_id']),
        'signed_amount': t['kind'] == 'income' ? t['amount'] : -(t['amount'] as num)});
      if (t['kind'] == 'transfer') {
        out.add({...common, 'kind': 'transfer_in', 'account_id': t['to_account_id'], 'other_account_id': t['account_id'], 'signed_amount': t['amount']});
      }
    }
    for (final p in sales._payments) {
      final i = sales._installments.firstWhere((i) => i['id'] == p['installment_id']);
      final c = sales._contracts.firstWhere((c) => c['id'] == i['contract_id']);
      final cu = sales._customers.firstWhere((x) => x['id'] == c['customer_id']);
      out.add({
        'id': p['id'], 'source': 'payment', 'kind': 'collection',
        'account_id': p['account_id'] ?? (p['method'] == 'cash' ? 'a1' : 'a2'),
        'signed_amount': p['amount'], 'amount': p['amount'], 'entry_date': p['paid_on'] ?? dbDate(DateTime.now()),
        'category': 'تحصيل أقساط',
        'description': 'إيصال ${p['receipt_no']} • ${cu['full_name']} • ${i['seq'] == 0 ? 'المقدم' : 'القسط ${i['seq']}'}',
        'project_id': sales._unit(c['unit_id'] as String)['project_id'],
        'status': p['status'], 'created_by': p['created_by'], 'created_at': p['paid_on'] ?? '', 'reject_reason': p['reject_reason'],
      });
    }
    out.sort((a, b) {
      final d = '${b['entry_date']}'.compareTo('${a['entry_date']}');
      return d != 0 ? d : '${b['created_at']}'.compareTo('${a['created_at']}');
    });
    return out;
  }

  num _sum(String accountId, String status) => _ledgerRows()
      .where((l) => l['account_id'] == accountId && l['status'] == status)
      .fold<num>(0, (s, l) => s + (l['signed_amount'] as num));

  Map<String, dynamic> _balanceRow(Map<String, dynamic> a) => {
        ...a,
        'balance': (a['opening_balance'] as num) + _sum(a['id'] as String, 'approved'),
        'pending_amount': _sum(a['id'] as String, 'pending'),
      };

  @override
  Future<List<Account>> fetchAccounts() async {
    await _delay();
    return _accounts.map(_balanceRow).map(Account.fromMap).toList();
  }

  @override
  Future<void> createAccount(Map<String, dynamic> data) async {
    await _delay();
    if (!isReviewer) throw const NotAllowedException('إضافة الخزن للمراجع بس');
    _accounts.add({...data, 'id': 'a${_seq++}', 'opening_balance': num.parse('${data['opening_balance']}'), 'is_active': true});
  }

  @override
  Future<void> updateAccount(String id, Map<String, dynamic> data) async {
    await _delay();
    if (!isReviewer) throw const NotAllowedException('تعديل الخزن للمراجع بس');
    final a = _accounts.firstWhere((a) => a['id'] == id);
    a.addAll({...data, if (data.containsKey('opening_balance')) 'opening_balance': num.parse('${data['opening_balance']}')});
  }

  @override
  Future<List<LedgerEntry>> fetchLedger({String? accountId, int limit = 200}) async {
    await _delay();
    return _ledgerRows()
        .where((l) => accountId == null || l['account_id'] == accountId)
        .take(limit)
        .map(LedgerEntry.fromMap)
        .toList();
  }

  // نفس validate_transaction
  void _validate(Map<String, dynamic> t, {String? ignoreId}) {
    final kind = t['kind'];
    if ((kind == 'transfer') != (t['to_account_id'] != null)) throw const NotAllowedException('فيه قيمة غير مسموح بيها');
    if (t['to_account_id'] != null && t['to_account_id'] == t['account_id']) throw const NotAllowedException('لازم خزنة مختلفة');
    final acc = _accounts.firstWhere((a) => a['id'] == t['account_id']);
    if (acc['is_active'] != true) throw const NotAllowedException('الخزنة دي مقفولة');
    if (t['party_id'] != null && kind != 'expense') throw const NotAllowedException('فيه قيمة غير مسموح بيها');
    if (t['party_id'] != null && t['status'] == 'approved' &&
        parties?._parties.firstWhere((p) => p['id'] == t['party_id'])['status'] != 'approved') {
      throw const NotAllowedException('اعتمد المقاول/المورد الأول');
    }
    if (t['status'] == 'approved' && (kind == 'expense' || kind == 'transfer') && acc['kind'] == 'cash') {
      final bal = (acc['opening_balance'] as num) + _sum(acc['id'] as String, 'approved') +
          (ignoreId == null ? 0 : _ledgerRows().where((l) => l['id'] == ignoreId && l['account_id'] == acc['id'] && l['status'] == 'approved').fold<num>(0, (s, l) => s - (l['signed_amount'] as num)));
      if (bal - (t['amount'] as num) < 0) {
        throw NotAllowedException('رصيد الخزنة مش كفاية (الرصيد ${bal.toStringAsFixed(2)})');
      }
    }
  }

  Map<String, dynamic> _normalize(Map<String, dynamic> d) => {...d, if (d.containsKey('amount')) 'amount': num.parse('${d['amount']}')};

  @override
  Future<void> createTxn(Map<String, dynamic> data) async {
    _seed();
    await _delay();
    final row = {
      ..._normalize(data),
      'id': 't${_seq++}',
      'created_by': me,
      'created_at': DateTime.now().toIso8601String(),
      'status': isReviewer ? 'approved' : 'pending',
      'reject_reason': null,
    };
    _validate(row);
    _txns.add(row);
  }

  @override
  Future<void> updateTxn(String id, Map<String, dynamic> data) async {
    _seed();
    await _delay();
    final row = _txns.firstWhere((t) => t['id'] == id);
    if (!isReviewer && (row['created_by'] != me || row['status'] == 'approved')) {
      throw const NotAllowedException('مش مسموح لك تعدّل الحركة دي');
    }
    if (row['status'] == 'approved') {
      throw const NotAllowedException('الحركة معتمدة ومينفعش تتعدّل. اعمل حركة عكسية لو فيه غلط');
    }
    final next = {...row, ..._normalize(data)};
    if (!isReviewer) {
      next['status'] = 'pending';
      next['reject_reason'] = null;
    } else if (next['status'] != 'rejected') {
      next['reject_reason'] = null;
    }
    _validate(next);
    row
      ..clear()
      ..addAll(next);
  }

  @override
  Future<void> deleteTxn(String id) async {
    _seed();
    await _delay();
    final row = _txns.firstWhere((t) => t['id'] == id);
    if (row['status'] == 'approved' || row['cancelled_at'] != null || (!isReviewer && row['created_by'] != me)) {
      throw const NotAllowedException('مينفعش تمسح حركة معتمدة أو حركة حد تاني');
    }
    _txns.remove(row);
  }

  @override
  Future<void> cancelApproval(String table, String id, String reason) async {
    _seed();
    await _delay();
    if (!isReviewer) throw const NotAllowedException('إلغاء الاعتماد للمراجع بس');
    if (reason.trim().isEmpty) throw const NotAllowedException('لازم تكتب سبب الإلغاء');
    final rows = switch (table) {
      'payments' => sales._payments,
      'claims' => parties!._claims,
      _ => _txns,
    };
    final row = rows.firstWhere((r) => r['id'] == id);
    if (row['status'] != 'approved') throw const NotAllowedException('دي مش معتمدة أصلًا');
    // الخزن اللي رصيدها هيقل بالإلغاء
    final affected = <Object?>[
      if (table == 'payments') row['account_id'] ?? (row['method'] == 'cash' ? 'a1' : 'a2'),
      if (table == 'transactions' && row['kind'] == 'income') row['account_id'],
      if (table == 'transactions' && row['kind'] == 'transfer') row['to_account_id'],
    ];
    final before = Map<String, dynamic>.from(row);
    row
      ..['status'] = 'rejected'
      ..['reject_reason'] = 'اتلغى بعد الاعتماد: ${reason.trim()}'
      ..['cancelled_at'] = DateTime.now().toIso8601String();
    for (final a in _accounts.where((a) => affected.contains(a['id']) && a['kind'] == 'cash')) {
      final bal = _balanceRow(a)['balance'] as num;
      if (bal < 0) {
        row
          ..clear()
          ..addAll(before);
        throw NotAllowedException('مينفعش تلغي: رصيد ${a['name']} (${bal.toStringAsFixed(2)}) هيبقى بالسالب. سجّل الحركة العكسية الأول أو حوّل فلوس للخزنة');
      }
    }
  }

  @override
  Future<List<Txn>> fetchPendingTxns() async {
    _seed();
    await _delay();
    String? name(Object? id) => id == null ? null : _accounts.where((a) => a['id'] == id).map((a) => a['name'] as String).firstOrNull;
    String? project(Object? id) =>
        id == null ? null : sales.projects._projects.where((p) => p['id'] == id).map((p) => p['name'] as String).firstOrNull;
    return _txns
        .where((t) => t['status'] == 'pending')
        .map((t) => Txn.fromMap({
              ...t,
              'creator': {'full_name': _users[t['created_by']]},
              'account': {'name': name(t['account_id'])},
              'to_account': t['to_account_id'] == null ? null : {'name': name(t['to_account_id'])},
              'project': t['project_id'] == null ? null : {'name': project(t['project_id'])},
              'party': t['party_id'] == null ? null : {'name': _partyName(t['party_id'])},
            }))
        .toList();
  }

  @override
  Future<void> setReview(String id, {required bool approve, String? reason}) async {
    if (!isReviewer) throw const NotAllowedException('المراجعة للمراجع بس');
    await updateTxn(id, {'status': approve ? 'approved' : 'rejected', 'reject_reason': approve ? null : reason});
  }
}


class DemoPartiesRepository implements PartiesRepository {
  final DemoSession session;
  final DemoTreasuryRepository treasury;
  DemoPartiesRepository(this.session, this.treasury) {
    treasury.parties = this;
  }

  String get me => session.userId ?? '';
  bool get isReviewer => session.isReviewer;
  int _seq = 1200;

  Future<void> _delay() => Future.delayed(const Duration(milliseconds: 250));
  String _ago(int days) => dbDate(DateTime.now().subtract(Duration(days: days)));

  final List<Map<String, dynamic>> _parties = [
    {'id': 'pt1', 'kind': 'contractor', 'name': 'م. سامي عبد الحميد', 'phone': '0101 222 3344', 'specialty': 'خرسانة', 'status': 'approved', 'created_by': 'u-reviewer'},
    {'id': 'pt2', 'kind': 'supplier', 'name': 'مؤسسة النور للحديد', 'phone': '0573 456 789', 'specialty': 'حديد', 'status': 'approved', 'created_by': 'u-mohamed'},
    {'id': 'pt3', 'kind': 'contractor', 'name': 'الحاج رضا للكهرباء', 'phone': '0109 876 5432', 'specialty': 'كهرباء', 'status': 'pending', 'created_by': 'u-ahmed'},
  ];
  late final List<Map<String, dynamic>> _claims = [
    {'id': 'cl1', 'party_id': 'pt1', 'project_id': 'p1', 'claim_no': '2', 'claim_date': _ago(60), 'description': 'خرسانة الأدوار من 1 لـ 3', 'gross_amount': 280000, 'deductions': 14000, 'status': 'approved', 'created_by': 'u-ahmed'},
    {'id': 'cl2', 'party_id': 'pt1', 'project_id': 'p1', 'claim_no': '3', 'claim_date': _ago(20), 'description': 'صب سقف الدور الرابع والخامس', 'gross_amount': 210000, 'deductions': 10500, 'status': 'approved', 'created_by': 'u-ahmed'},
    {'id': 'cl3', 'party_id': 'pt1', 'project_id': 'p1', 'claim_no': '4', 'claim_date': _ago(2), 'description': 'صب سقف الدور السادس', 'gross_amount': 120000, 'deductions': 6000, 'status': 'pending', 'created_by': 'u-ahmed'},
    {'id': 'cl4', 'party_id': 'pt2', 'project_id': 'p2', 'claim_no': '112', 'claim_date': _ago(26), 'description': '6 طن حديد 16 مم', 'gross_amount': 185000, 'deductions': 0, 'status': 'approved', 'created_by': 'u-mohamed'},
    {'id': 'cl5', 'party_id': 'pt2', 'project_id': 'p1', 'claim_no': '131', 'claim_date': _ago(5), 'description': '4 طن حديد 12 مم', 'gross_amount': 128000, 'deductions': 3000, 'status': 'approved', 'created_by': 'u-mohamed'},
  ];

  num _net(Map<String, dynamic> c) => (c['gross_amount'] as num) - (c['deductions'] as num);

  Map<String, dynamic> _partyView(Map<String, dynamic> p) {
    treasury._seed();
    final cl = _claims.where((c) => c['party_id'] == p['id']);
    final pays = treasury._txns.where((t) => t['party_id'] == p['id']);
    num sum(Iterable<Map<String, dynamic>> rows, String st, num Function(Map<String, dynamic>) f) =>
        rows.where((r) => r['status'] == st).fold<num>(0, (s, r) => s + f(r));
    final claims = sum(cl, 'approved', _net), paid = sum(pays, 'approved', (t) => t['amount'] as num);
    return {
      ...p,
      'creator': {'full_name': _users[p['created_by']]},
      'claims_total': claims,
      'claims_pending': sum(cl, 'pending', _net),
      'paid_total': paid,
      'paid_pending': sum(pays, 'pending', (t) => t['amount'] as num),
      'balance': claims - paid,
    };
  }

  Map<String, dynamic> _claimView(Map<String, dynamic> c) {
    final p = _parties.firstWhere((x) => x['id'] == c['party_id']);
    final proj = treasury.sales.projects._projects.where((x) => x['id'] == c['project_id']);
    return {
      ...c,
      'net_amount': _net(c),
      'creator': {'full_name': _users[c['created_by']]},
      'party': {'name': p['name'], 'kind': p['kind']},
      'project': proj.isEmpty ? null : {'name': proj.first['name']},
    };
  }

  void _checkCanEdit(Map<String, dynamic> row) {
    if (!isReviewer && (row['created_by'] != me || row['status'] == 'approved')) {
      throw const NotAllowedException('مش مسموح لك تعدّل البيانات دي');
    }
  }

  void _checkCanDelete(Map<String, dynamic> row) {
    if (row['status'] == 'approved' || row['cancelled_at'] != null || (!isReviewer && row['created_by'] != me)) {
      throw const NotAllowedException('مينفعش تمسح بيانات معتمدة أو بيانات حد تاني');
    }
  }

  Map<String, dynamic> _insert(Map<String, dynamic> d) => {
        ...d,
        'id': 'n${_seq++}',
        'created_by': me,
        'status': isReviewer ? 'approved' : 'pending',
        'reject_reason': null,
      };

  void _update(Map<String, dynamic> row, Map<String, dynamic> d) {
    _checkCanEdit(row);
    row.addAll(d);
    if (!isReviewer) {
      row['status'] = 'pending';
      row['reject_reason'] = null;
    } else if (row['status'] != 'rejected') {
      row['reject_reason'] = null;
    }
  }

  Map<String, dynamic> _money(Map<String, dynamic> d) => {
        ...d,
        if (d.containsKey('gross_amount')) 'gross_amount': num.parse('${d['gross_amount']}'),
        if (d.containsKey('deductions')) 'deductions': num.parse('${d['deductions'] ?? 0}'),
      };

  void _validateClaim(Map<String, dynamic> c) {
    if ((c['deductions'] as num) > (c['gross_amount'] as num)) throw const NotAllowedException('الخصم أكبر من القيمة');
    if (c['status'] == 'approved' && _parties.firstWhere((p) => p['id'] == c['party_id'])['status'] != 'approved') {
      throw const NotAllowedException('اعتمد المقاول/المورد الأول');
    }
  }

  @override
  Future<List<Party>> fetchParties() async {
    await _delay();
    return (_parties.map(_partyView).map(Party.fromMap).toList()..sort((a, b) => a.name.compareTo(b.name)));
  }

  @override
  Future<Party> fetchParty(String id) async {
    await _delay();
    return Party.fromMap(_partyView(_parties.firstWhere((p) => p['id'] == id)));
  }

  @override
  Future<void> createParty(Map<String, dynamic> data) async {
    await _delay();
    _parties.add(_insert(data));
  }

  @override
  Future<void> updateParty(String id, Map<String, dynamic> data) async {
    await _delay();
    _update(_parties.firstWhere((p) => p['id'] == id), data);
  }

  @override
  Future<void> deleteParty(String id) async {
    await _delay();
    final row = _parties.firstWhere((p) => p['id'] == id);
    _checkCanDelete(row);
    if (_claims.any((c) => c['party_id'] == id) || treasury._txns.any((t) => t['party_id'] == id)) {
      throw const NotAllowedException('مينفعش، فيه بيانات تانية مرتبطة بيها');
    }
    _parties.remove(row);
  }

  @override
  Future<List<Claim>> fetchClaims(String partyId) async {
    await _delay();
    return (_claims.where((c) => c['party_id'] == partyId).map(_claimView).map(Claim.fromMap).toList()
      ..sort((a, b) => b.date.compareTo(a.date)));
  }

  @override
  Future<void> createClaim(Map<String, dynamic> data) async {
    await _delay();
    final row = _insert(_money(data));
    _validateClaim(row);
    _claims.add(row);
  }

  @override
  Future<void> updateClaim(String id, Map<String, dynamic> data) async {
    await _delay();
    final row = _claims.firstWhere((c) => c['id'] == id);
    if (row['status'] == 'approved') throw const NotAllowedException('المستخلص معتمد ومينفعش يتعدّل');
    final next = {...row};
    _update(next, _money(data));
    _validateClaim(next);
    row
      ..clear()
      ..addAll(next);
  }

  @override
  Future<void> deleteClaim(String id) async {
    await _delay();
    final row = _claims.firstWhere((c) => c['id'] == id);
    _checkCanDelete(row);
    _claims.remove(row);
  }

  @override
  Future<List<PartyPayment>> fetchPayments(String partyId) async {
    treasury._seed();
    await _delay();
    String? acc(Object? id) => treasury._accounts.where((a) => a['id'] == id).map((a) => a['name'] as String).firstOrNull;
    return (treasury._txns
        .where((t) => t['party_id'] == partyId)
        .map((t) => PartyPayment.fromMap({
              ...t,
              'creator': {'full_name': _users[t['created_by']]},
              'account': {'name': acc(t['account_id'])},
            }))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date)));
  }

  @override
  Future<List<Party>> fetchPendingParties() async {
    await _delay();
    return _parties.where((p) => p['status'] == 'pending').map(_partyView).map(Party.fromMap).toList();
  }

  @override
  Future<List<Claim>> fetchPendingClaims() async {
    await _delay();
    return _claims.where((c) => c['status'] == 'pending').map(_claimView).map(Claim.fromMap).toList();
  }

  @override
  Future<void> setReview(String table, String id, {required bool approve, String? reason}) async {
    if (!isReviewer) throw const NotAllowedException('المراجعة للمراجع بس');
    final d = {'status': approve ? 'approved' : 'rejected', 'reject_reason': approve ? null : reason};
    if (table == 'parties') {
      await updateParty(id, d);
    } else {
      await updateClaim(id, d);
    }
  }
}


class DemoReportsRepository implements ReportsRepository {
  final DemoSession session;
  final DemoTreasuryRepository treasury;
  final DemoPartiesRepository parties;
  DemoReportsRepository(this.session, this.treasury, this.parties);

  DemoSalesRepository get sales => treasury.sales;
  DemoProjectsRepository get projects => sales.projects;

  Future<void> _delay() => Future.delayed(const Duration(milliseconds: 250));

  void _seed() {
    sales._seed();
    treasury._seed();
  }

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  /// أقساط العقود المعتمدة مع بيانات العقد
  List<Map<String, dynamic>> _dueRows() {
    _seed();
    final out = <Map<String, dynamic>>[];
    for (final c in sales._contracts.where((c) => c['status'] == 'approved')) {
      final cv = sales._contractView(c);
      final cu = sales._customers.firstWhere((x) => x['id'] == c['customer_id']);
      for (final i in sales._installments.where((i) => i['contract_id'] == c['id']).map(sales._installmentView)) {
        final due = DateTime.parse(i['due_date'] as String);
        out.add({
          ...i,
          'remaining': (i['amount'] as num) - (i['paid'] as num),
          'days_late': _today.difference(due).inDays,
          'customer_id': c['customer_id'],
          'customer_name': cv['customer_name'],
          'phone': cu['phone'],
          'unit_title': cv['unit_title'],
          'project_name': cv['project_name'],
        });
      }
    }
    return out;
  }

  List<Map<String, dynamic>> _late() =>
      _dueRows().where((r) => r['pay_state'] == 'late').toList()..sort((a, b) => (b['days_late'] as int).compareTo(a['days_late'] as int));

  List<Map<String, dynamic>> _upcoming(int days) => _dueRows().where((r) {
        final d = DateTime.parse(r['due_date'] as String);
        return (r['pay_state'] == 'upcoming' || r['pay_state'] == 'partial') && !d.isBefore(_today) && !d.isAfter(_today.add(Duration(days: days)));
      }).toList()
        ..sort((a, b) => (a['due_date'] as String).compareTo(b['due_date'] as String));

  @override
  Future<DashboardSummary> fetchDashboard() async {
    _seed();
    await _delay();
    final monthStart = DateTime(_today.year, _today.month, 1);
    bool inMonth(Object? d) => d != null && !DateTime.parse('$d').isBefore(monthStart);
    num sumTx(String kind) => treasury._txns
        .where((t) => t['status'] == 'approved' && t['kind'] == kind && inMonth(t['txn_date']))
        .fold<num>(0, (s, t) => s + (t['amount'] as num));
    final late = _late();
    final units = projects._units.where((u) => u['status'] == 'approved');
    int pending(List<Map<String, dynamic>> rows) => rows.where((r) => r['status'] == 'pending').length;
    return DashboardSummary.fromMap({
      'collected_month': sales._payments
          .where((p) => p['status'] == 'approved' && inMonth(p['paid_on']))
          .fold<num>(0, (s, p) => s + (p['amount'] as num)),
      'expenses_month': sumTx('expense'),
      'income_month': sumTx('income'),
      'late_total': late.fold<num>(0, (s, r) => s + (r['remaining'] as num)),
      'late_customers': late.map((r) => r['customer_id']).toSet().length,
      'cash_total': treasury._accounts.where((a) => a['is_active'] == true).map(treasury._balanceRow).fold<num>(0, (s, a) => s + (a['balance'] as num)),
      'due_to_parties': parties._parties
          .where((p) => p['status'] == 'approved')
          .map(parties._partyView)
          .where((p) => (p['balance'] as num) > 0)
          .fold<num>(0, (s, p) => s + (p['balance'] as num)),
      'units_available': units.where((u) => u['sale_state'] == 'available').length,
      'units_reserved': units.where((u) => u['sale_state'] == 'reserved').length,
      'units_sold': units.where((u) => u['sale_state'] == 'sold').length,
      'pending_reviews': pending(projects._projects) + pending(projects._units) + pending(sales._customers) + pending(sales._contracts) +
          pending(sales._payments) + pending(treasury._txns) + pending(parties._parties) + pending(parties._claims),
      'upcoming': _upcoming(14).take(8).toList(),
      'late': late.take(8).toList(),
    });
  }

  @override
  Future<List<DueItem>> fetchLate() async {
    await _delay();
    return _late().map(DueItem.fromMap).toList();
  }

  @override
  Future<List<DueItem>> fetchUpcoming({int days = 30}) async {
    await _delay();
    return _upcoming(days).map(DueItem.fromMap).toList();
  }

  @override
  Future<List<ProjectSummary>> fetchProjectSummaries() async {
    _seed();
    await _delay();
    final out = <ProjectSummary>[];
    for (final p in projects._projects.where((p) => p['status'] == 'approved')) {
      final units = projects._units.where((u) => u['project_id'] == p['id'] && u['status'] == 'approved').toList();
      final unitIds = units.map((u) => u['id']).toSet();
      final cs = sales._contracts.where((c) => c['status'] == 'approved' && unitIds.contains(c['unit_id'])).map(sales._contractView);
      num tx(String kind) => treasury._txns
          .where((t) => t['project_id'] == p['id'] && t['status'] == 'approved' && t['kind'] == kind)
          .fold<num>(0, (s, t) => s + (t['amount'] as num));
      out.add(ProjectSummary.fromMap({
        'id': p['id'],
        'name': p['name'],
        'units_total': units.length,
        'units_available': units.where((u) => u['sale_state'] == 'available').length,
        'units_reserved': units.where((u) => u['sale_state'] == 'reserved').length,
        'units_sold': units.where((u) => u['sale_state'] == 'sold').length,
        'sales_total': cs.fold<num>(0, (s, c) => s + (c['total_price'] as num)),
        'collected': cs.fold<num>(0, (s, c) => s + (c['paid'] as num)),
        'late_amount': cs.fold<num>(0, (s, c) => s + (c['late_amount'] as num)),
        'expenses': tx('expense'),
        'other_income': tx('income'),
        'claims_total': parties._claims
            .where((c) => c['project_id'] == p['id'] && c['status'] == 'approved')
            .fold<num>(0, (s, c) => s + parties._net(c)),
      }));
    }
    return out..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<List<ExpenseRow>> fetchExpenseBreakdown() async {
    _seed();
    await _delay();
    final groups = <String, Map<String, dynamic>>{};
    for (final t in treasury._txns.where((t) => t['status'] == 'approved' && t['kind'] == 'expense')) {
      final d = DateTime.parse(t['txn_date'] as String);
      final month = dbDate(DateTime(d.year, d.month, 1));
      final cat = (t['category'] ?? 'بدون بند') as String;
      final key = '${t['project_id']}|$cat|$month';
      final g = groups.putIfAbsent(key, () => {'project_id': t['project_id'], 'category': cat, 'month': month, 'total': 0, 'entries': 0});
      g['total'] = (g['total'] as num) + (t['amount'] as num);
      g['entries'] = (g['entries'] as int) + 1;
    }
    return groups.values.map(ExpenseRow.fromMap).toList();
  }

  @override
  Future<List<LedgerEntry>> fetchApprovedLedger({String? accountId, DateTime? to}) async {
    await _delay();
    return treasury
        ._ledgerRows()
        .where((l) => l['status'] == 'approved' && (accountId == null || l['account_id'] == accountId))
        .where((l) => to == null || !DateTime.parse('${l['entry_date']}').isAfter(to))
        .map(LedgerEntry.fromMap)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  @override
  Future<Map<String, List<Map<String, dynamic>>>> fetchExportTables() async {
    _seed();
    await _delay();
    return {
      'projects': projects._projects,
      'units': projects._units,
      'customers_view': sales._customers.map(sales._customerView).toList(),
      'contracts_view': sales._contracts.map(sales._contractView).toList(),
      'installments_view': sales._installments.map(sales._installmentView).toList(),
      'payments': sales._payments,
      'account_balances': treasury._accounts.map(treasury._balanceRow).toList(),
      'ledger_view': treasury._ledgerRows(),
      'parties_view': parties._parties.map(parties._partyView).toList(),
      'claims': parties._claims.map((c) => {...c, 'net_amount': parties._net(c)}).toList(),
      'profiles': [for (final e in _users.entries) {'id': e.key, 'full_name': e.value, 'role': e.key == 'u-reviewer' ? 'reviewer' : 'entry'}],
    };
  }
}
