import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors.dart';
import 'project.dart';
import 'unit.dart';

class ProjectsRepository {
  final SupabaseClient _db;
  ProjectsRepository(this._db);

  static const _projectSelect =
      '*, creator:profiles!projects_created_by_fkey(full_name)';
  static const _unitSelect =
      '*, project:projects(name), creator:profiles!units_created_by_fkey(full_name)';

  // ---------------- المشاريع ----------------
  Future<List<Project>> fetchProjects() async {
    final rows = await _db
        .from('projects')
        .select(_projectSelect)
        .order('created_at', ascending: false);
    return rows.map(Project.fromMap).toList();
  }

  Future<void> createProject(Map<String, dynamic> data) async {
    await _db.from('projects').insert(data);
  }

  Future<void> updateProject(String id, Map<String, dynamic> data) =>
      _updateChecked('projects', id, data);

  Future<void> deleteProject(String id) => _deleteChecked('projects', id);

  // ---------------- الوحدات ----------------
  Future<List<Unit>> fetchUnits(String projectId) async {
    final rows = await _db
        .from('units')
        .select(_unitSelect)
        .eq('project_id', projectId)
        .order('building', ascending: true)
        .order('unit_number', ascending: true);
    return rows.map(Unit.fromMap).toList();
  }

  Future<void> createUnit(Map<String, dynamic> data) async {
    await _db.from('units').insert(data);
  }

  Future<void> updateUnit(String id, Map<String, dynamic> data) =>
      _updateChecked('units', id, data);

  Future<void> deleteUnit(String id) => _deleteChecked('units', id);

  // ---------------- المراجعة ----------------
  Future<List<Project>> fetchPendingProjects() async {
    final rows = await _db
        .from('projects')
        .select(_projectSelect)
        .eq('status', 'pending')
        .order('updated_at', ascending: true);
    return rows.map(Project.fromMap).toList();
  }

  Future<List<Unit>> fetchPendingUnits() async {
    final rows = await _db
        .from('units')
        .select(_unitSelect)
        .eq('status', 'pending')
        .order('updated_at', ascending: true);
    return rows.map(Unit.fromMap).toList();
  }

  /// table = 'projects' | 'units'
  Future<void> setReview(
    String table,
    String id, {
    required bool approve,
    String? reason,
  }) =>
      _updateChecked(table, id, {
        'status': approve ? 'approved' : 'rejected',
        'reject_reason': approve ? null : reason,
      });

  // ---------------- أدوات ----------------
  /// الـ RLS لما يمنع تعديل مبيرجعش خطأ، بيعدّل صفر صفوف.
  /// فبنطلب الصف المتعدّل، ولو مرجعش حاجة يبقى مش مسموح.
  Future<void> _updateChecked(
      String table, String id, Map<String, dynamic> data) async {
    final rows = await _db.from(table).update(data).eq('id', id).select('id');
    if (rows.isEmpty) {
      throw const NotAllowedException('مش مسموح لك تعدّل البيانات دي');
    }
  }

  Future<void> _deleteChecked(String table, String id) async {
    final rows = await _db.from(table).delete().eq('id', id).select('id');
    if (rows.isEmpty) {
      throw const NotAllowedException('مينفعش تمسح بيانات معتمدة أو بيانات حد تاني');
    }
  }
}
