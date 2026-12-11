import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../../../core/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../projects/data/projects_repository.dart';
import '../../projects/presentation/project_form_screen.dart';
import '../../projects/presentation/unit_form_screen.dart';
import '../logic/review_cubit.dart';

/// شاشة المراجع: كل اللي مستني موافقة في مكان واحد
class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key});

  Future<void> _approve(BuildContext context, String table, String id) async {
    final error =
        await context.read<ReviewCubit>().decide(table, id, approve: true);
    if (!context.mounted) return;
    showMessage(context, error ?? 'اتعتمد ✓', error: error != null);
  }

  Future<void> _reject(BuildContext context, String table, String id) async {
    final reason = await askRejectReason(context);
    if (reason == null || !context.mounted) return;
    final error = await context
        .read<ReviewCubit>()
        .decide(table, id, approve: false, reason: reason);
    if (!context.mounted) return;
    showMessage(context, error ?? 'اترفض ورجع للمدخل', error: error != null);
  }

  /// التعديل بيحفظ التغيير ويسيبه قيد المراجعة، وبعدها المراجع يعتمده
  Future<String?> Function(Map<String, dynamic>) _saver(
      BuildContext context, Future<void> Function(Map<String, dynamic>) save) {
    final cubit = context.read<ReviewCubit>();
    return (data) async {
      try {
        await save(data);
        await cubit.load();
        return null;
      } catch (e) {
        return friendlyError(e);
      }
    };
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<ProjectsRepository>();
    return Scaffold(
      appBar: AppBar(title: const Text('المراجعة')),
      body: BlocBuilder<ReviewCubit, ReviewState>(
        builder: (context, state) {
          final cubit = context.read<ReviewCubit>();
          if (state.loading && state.total == 0) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.error != null && state.total == 0) {
            return ErrorView(message: state.error!, onRetry: cubit.load);
          }
          if (state.total == 0) {
            return RefreshIndicator(
              onRefresh: cubit.load,
              child: const EmptyView(
                icon: Icons.task_alt_rounded,
                message: 'مفيش حاجة مستنية مراجعة 👌',
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: cubit.load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (state.projects.isNotEmpty) ...[
                  _SectionTitle('مشاريع (${state.projects.length})'),
                  for (final p in state.projects)
                    _ReviewCard(
                      kind: 'مشروع',
                      title: p.name,
                      lines: [
                        if ((p.location ?? '').isNotEmpty) p.location!,
                        if ((p.notes ?? '').isNotEmpty) p.notes!,
                      ],
                      by: p.creatorName,
                      onApprove: () => _approve(context, 'projects', p.id),
                      onReject: () => _reject(context, 'projects', p.id),
                      onEdit: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProjectFormScreen(
                            project: p,
                            onSave: _saver(
                                context, (d) => repo.updateProject(p.id, d)),
                          ),
                        ),
                      ),
                    ),
                ],
                if (state.units.isNotEmpty) ...[
                  _SectionTitle('وحدات (${state.units.length})'),
                  for (final u in state.units)
                    _ReviewCard(
                      kind: 'وحدة',
                      title: u.title,
                      lines: [
                        if (u.projectName != null) 'المشروع: ${u.projectName}',
                        '${formatNumber(u.area)} م²  •  ${formatMoney(u.price)}  •  ${u.saleState.label}',
                      ],
                      by: u.creatorName,
                      onApprove: () => _approve(context, 'units', u.id),
                      onReject: () => _reject(context, 'units', u.id),
                      onEdit: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => UnitFormScreen(
                            unit: u,
                            onSave:
                                _saver(context, (d) => repo.updateUnit(u.id, d)),
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(text,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );
}

class _ReviewCard extends StatelessWidget {
  final String kind;
  final String title;
  final List<String> lines;
  final String? by;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onEdit;

  const _ReviewCard({
    required this.kind,
    required this.title,
    required this.lines,
    required this.by,
    required this.onApprove,
    required this.onReject,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$kind: $title',
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            for (final l in lines) InfoLine(Icons.info_outline, l),
            if (by != null) InfoLine(Icons.person_outline, 'أضافه: $by'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(42),
                      backgroundColor: const Color(0xFF16A34A),
                    ),
                    onPressed: onApprove,
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('اعتماد'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(42),
                      foregroundColor: const Color(0xFFDC2626),
                    ),
                    onPressed: onReject,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('رفض'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'تعديل',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
