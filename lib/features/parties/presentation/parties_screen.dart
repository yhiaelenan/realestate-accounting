import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/formatters.dart';
import '../../../core/list_state.dart';
import '../../../core/review_status.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/user_profile.dart';
import '../../projects/data/projects_repository.dart';
import '../../treasury/data/treasury_repository.dart';
import '../data/parties_repository.dart';
import '../data/party_models.dart';
import '../logic/parties_cubits.dart';
import 'party_form_screen.dart';
import 'party_screen.dart';

const _red = Color(0xFFDC2626);
const _green = Color(0xFF16A34A);

/// قايمة المقاولين والموردين ومستحقاتهم
class PartiesScreen extends StatefulWidget {
  const PartiesScreen({super.key});

  /// بتفتح الشاشة ومعاها الـ cubit بتاعها
  static Route<void> route(BuildContext context) {
    final repo = context.read<PartiesRepository>();
    final treasury = context.read<TreasuryRepository>();
    final projects = context.read<ProjectsRepository>();
    final user = context.read<UserProfile>();
    return MaterialPageRoute(
      builder: (_) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider.value(value: repo),
          RepositoryProvider.value(value: treasury),
          RepositoryProvider.value(value: projects),
          RepositoryProvider.value(value: user),
        ],
        child: BlocProvider(create: (_) => PartiesCubit(repo)..load(), child: const PartiesScreen()),
      ),
    );
  }

  @override
  State<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends State<PartiesScreen> {
  String _search = '';
  PartyKind? _kind;

  void _add() {
    final cubit = context.read<PartiesCubit>();
    Navigator.push(context, MaterialPageRoute(builder: (_) => PartyFormScreen(initialKind: _kind, onSave: cubit.create)));
  }

  Future<void> _open(Party p) async {
    final cubit = context.read<PartiesCubit>();
    await Navigator.push(context, PartyScreen.route(context, p.id));
    cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('المقاولين والموردين')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('إضافة'),
      ),
      body: BlocBuilder<PartiesCubit, ListState<Party>>(
        builder: (context, state) {
          final cubit = context.read<PartiesCubit>();
          if (state.loading && state.items.isEmpty) return const Center(child: CircularProgressIndicator());
          if (state.error != null && state.items.isEmpty) return ErrorView(message: state.error!, onRetry: cubit.load);
          final q = _search.trim();
          final shown = state.items.where((p) {
            final m = q.isEmpty || p.name.contains(q) || (p.specialty ?? '').contains(q);
            return m && (_kind == null || p.kind == _kind);
          }).toList();
          final due = shown.where((p) => p.balance > 0).fold<num>(0, (s, p) => s + p.balance);
          int count(PartyKind k) => state.items.where((p) => p.kind == k).length;
          return RefreshIndicator(
            onRefresh: cubit.load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
              children: [
                Card(
                  color: const Color(0xFFFEF2F2),
                  child: ListTile(
                    leading: const Icon(Icons.account_balance_outlined, color: _red),
                    title: const Text('إجمالي المستحق ليهم', style: TextStyle(fontSize: 13)),
                    trailing: Text(formatMoney(due), style: const TextStyle(color: _red, fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(hintText: 'دوّر بالاسم أو التخصص', prefixIcon: Icon(Icons.search), isDense: true),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, children: [
                  ChoiceChip(label: Text('الكل (${state.items.length})'), selected: _kind == null, onSelected: (_) => setState(() => _kind = null)),
                  for (final k in PartyKind.values)
                    ChoiceChip(label: Text('${k.plural} (${count(k)})'), selected: _kind == k, onSelected: (_) => setState(() => _kind = k)),
                ]),
                const SizedBox(height: 12),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Text('مفيش حد هنا لسه', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                  )
                else
                  for (final p in shown) PartyCard(party: p, onTap: () => _open(p)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class PartyCard extends StatelessWidget {
  final Party party;
  final VoidCallback onTap;
  const PartyCard({super.key, required this.party, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = party;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            CircleAvatar(backgroundColor: scheme.primaryContainer, child: Icon(p.kind.icon, color: scheme.primary, size: 20)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(p.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))),
                  const SizedBox(width: 6),
                  if (p.status != ReviewStatus.approved) StatusChip(p.status),
                ]),
                Text([p.kind.label, if ((p.specialty ?? '').isNotEmpty) p.specialty!].join(' • '),
                    style: const TextStyle(color: Colors.black54, fontSize: 13)),
                RejectReasonLine(p.rejectReason),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(
                p.balance > 0 ? 'ليه' : (p.balance < 0 ? 'واخد مقدم' : 'خالص'),
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
              if (p.balance != 0)
                Text(formatMoney(p.balance.abs()),
                    style: TextStyle(fontWeight: FontWeight.bold, color: p.balance > 0 ? _red : _green)),
            ]),
          ]),
        ),
      ),
    );
  }
}
