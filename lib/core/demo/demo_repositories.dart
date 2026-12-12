// وضع تجريبي: بيانات أمثلة في الذاكرة من غير Supabase.
// بيتشغّل بـ --dart-define=DEMO=true (و DEMO_ROLE=entry أو reviewer)
// وبيطبّق نفس قواعد المراجعة اللي في قاعدة البيانات علشان التجربة تبقى حقيقية.
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/data/user_profile.dart';
import '../../features/projects/data/project.dart';
import '../../features/projects/data/projects_repository.dart';
import '../../features/projects/data/unit.dart';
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
