import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/list_state.dart';
import '../../../core/permissions.dart';
import '../../../core/review_status.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/user_profile.dart';
import '../data/project.dart';
import '../data/projects_repository.dart';
import '../logic/projects_cubit.dart';
import '../logic/units_cubit.dart';
import 'project_form_screen.dart';
import 'project_units_screen.dart';

class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});

  void _openForm(BuildContext context, {Project? project}) {
    final cubit = context.read<ProjectsCubit>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProjectFormScreen(
          project: project,
          onSave: (data) => project == null
              ? cubit.create(data)
              : cubit.update(project.id, data),
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, Project project) async {
    final ok = await confirm(
      context,
      title: 'مسح المشروع',
      body: 'متأكد إنك عايز تمسح "${project.name}"؟',
      confirmLabel: 'مسح',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    final error = await context.read<ProjectsCubit>().delete(project.id);
    if (error != null && context.mounted) showMessage(context, error, error: true);
  }

  void _openUnits(BuildContext context, Project project) {
    final repo = context.read<ProjectsRepository>();
    final user = context.read<UserProfile>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(value: repo),
            RepositoryProvider.value(value: user),
          ],
          child: BlocProvider(
            create: (_) => UnitsCubit(repo, project.id)..load(),
            child: ProjectUnitsScreen(project: project),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.read<UserProfile>();
    return Scaffold(
      appBar: AppBar(title: const Text('المشاريع')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context),
        icon: const Icon(Icons.add),
        label: const Text('مشروع جديد'),
      ),
      body: BlocConsumer<ProjectsCubit, ListState<Project>>(
        listener: (context, state) {
          if (state.error != null && state.items.isNotEmpty) {
            showMessage(context, state.error!, error: true);
          }
        },
        builder: (context, state) {
          final cubit = context.read<ProjectsCubit>();
          if (state.loading && state.items.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.error != null && state.items.isEmpty) {
            return ErrorView(message: state.error!, onRetry: cubit.load);
          }
          return RefreshIndicator(
            onRefresh: cubit.load,
            child: state.items.isEmpty
                ? const EmptyView(
                    icon: Icons.apartment_outlined,
                    message: 'مفيش مشاريع لسه. دوس "مشروع جديد" وابدأ.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                    itemCount: state.items.length,
                    itemBuilder: (context, i) {
                      final p = state.items[i];
                      return _ProjectCard(
                        project: p,
                        onTap: () => _openUnits(context, p),
                        onEdit: canEdit(user, p)
                            ? () => _openForm(context, project: p)
                            : null,
                        onDelete: canDelete(user, p)
                            ? () => _delete(context, p)
                            : null,
                      );
                    },
                  ),
          );
        },
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  final Project project;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _ProjectCard({
    required this.project,
    required this.onTap,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            project.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(project.status),
                      ],
                    ),
                    if ((project.location ?? '').isNotEmpty)
                      InfoLine(Icons.place_outlined, project.location!),
                    if (project.creatorName != null)
                      InfoLine(Icons.person_outline, 'أضافه: ${project.creatorName}'),
                    RejectReasonLine(project.rejectReason),
                  ],
                ),
              ),
              if (onEdit != null || onDelete != null)
                PopupMenuButton<String>(
                  onSelected: (v) => v == 'edit' ? onEdit?.call() : onDelete?.call(),
                  itemBuilder: (_) => [
                    if (onEdit != null)
                      const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                    if (onDelete != null)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('مسح', style: TextStyle(color: Colors.red)),
                      ),
                  ],
                )
              else
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(Icons.chevron_left, color: Colors.black38),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
