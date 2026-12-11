import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/formatters.dart';
import '../../../core/list_state.dart';
import '../../../core/permissions.dart';
import '../../../core/review_status.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/user_profile.dart';
import '../data/project.dart';
import '../data/unit.dart';
import '../logic/units_cubit.dart';
import 'unit_form_screen.dart';

class ProjectUnitsScreen extends StatefulWidget {
  final Project project;
  const ProjectUnitsScreen({super.key, required this.project});

  @override
  State<ProjectUnitsScreen> createState() => _ProjectUnitsScreenState();
}

class _ProjectUnitsScreenState extends State<ProjectUnitsScreen> {
  SaleState? _filter; // null = الكل
  String _search = '';

  void _openForm({Unit? unit}) {
    final cubit = context.read<UnitsCubit>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UnitFormScreen(
          unit: unit,
          onSave: (data) =>
              unit == null ? cubit.create(data) : cubit.update(unit.id, data),
        ),
      ),
    );
  }

  Future<void> _delete(Unit unit) async {
    final ok = await confirm(
      context,
      title: 'مسح الوحدة',
      body: 'متأكد إنك عايز تمسح ${unit.title}؟',
      confirmLabel: 'مسح',
      danger: true,
    );
    if (!ok || !mounted) return;
    final error = await context.read<UnitsCubit>().delete(unit.id);
    if (error != null && mounted) showMessage(context, error, error: true);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.read<UserProfile>();
    return Scaffold(
      appBar: AppBar(title: Text(widget.project.name)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('وحدة جديدة'),
      ),
      body: BlocBuilder<UnitsCubit, ListState<Unit>>(
        builder: (context, state) {
          final cubit = context.read<UnitsCubit>();
          if (state.loading && state.items.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.error != null && state.items.isEmpty) {
            return ErrorView(message: state.error!, onRetry: cubit.load);
          }

          final all = state.items;
          final shown = all.where((u) {
            final matchesFilter = _filter == null || u.saleState == _filter;
            final q = _search.trim();
            final matchesSearch = q.isEmpty ||
                u.unitNumber.contains(q) ||
                (u.building ?? '').contains(q);
            return matchesFilter && matchesSearch;
          }).toList();

          return RefreshIndicator(
            onRefresh: cubit.load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
              children: [
                _Summary(units: all),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(
                    hintText: 'دوّر برقم الوحدة أو العمارة',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text('الكل (${all.length})'),
                      selected: _filter == null,
                      onSelected: (_) => setState(() => _filter = null),
                    ),
                    for (final s in SaleState.values)
                      ChoiceChip(
                        label: Text(
                            '${s.label} (${all.where((u) => u.saleState == s).length})'),
                        selected: _filter == s,
                        onSelected: (_) => setState(() => _filter = s),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Text('مفيش وحدات هنا',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54)),
                  )
                else
                  for (final u in shown)
                    _UnitCard(
                      unit: u,
                      onEdit: canEdit(user, u) ? () => _openForm(unit: u) : null,
                      onDelete: canDelete(user, u) ? () => _delete(u) : null,
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final List<Unit> units;
  const _Summary({required this.units});

  @override
  Widget build(BuildContext context) {
    // الإجماليات بتحسب المعتمد بس
    final approved = units.where((u) => u.status == ReviewStatus.approved);
    final total = approved.fold<num>(0, (s, u) => s + u.price);
    final sold = approved.where((u) => u.saleState == SaleState.sold);
    final soldValue = sold.fold<num>(0, (s, u) => s + u.price);

    Widget tile(String label, String value, IconData icon) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold)),
                ),
                Text(label,
                    style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ],
            ),
          ),
        );

    return Row(
      children: [
        tile('وحدات معتمدة', '${approved.length}', Icons.home_work_outlined),
        const SizedBox(width: 8),
        tile('قيمة الوحدات', formatMoney(total), Icons.account_balance_wallet_outlined),
        const SizedBox(width: 8),
        tile('قيمة المباع', formatMoney(soldValue), Icons.sell_outlined),
      ],
    );
  }
}

class _UnitCard extends StatelessWidget {
  final Unit unit;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  const _UnitCard({required this.unit, this.onEdit, this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(unit.title,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      StatusChip(unit.status),
                      Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: unit.saleState.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(unit.saleState.label,
                            style: TextStyle(
                                color: unit.saleState.color,
                                fontSize: 12,
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  InfoLine(Icons.square_foot_outlined,
                      '${formatNumber(unit.area)} م²  •  ${formatMoney(unit.price)}'),
                  if (unit.creatorName != null)
                    InfoLine(Icons.person_outline, 'أضافها: ${unit.creatorName}'),
                  RejectReasonLine(unit.rejectReason),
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
              ),
          ],
        ),
      ),
    );
  }
}
