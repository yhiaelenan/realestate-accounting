import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/formatters.dart';
import '../../../core/list_state.dart';
import '../../../core/review_status.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/user_profile.dart';
import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../logic/sales_cubits.dart';
import 'customer_form_screen.dart';
import 'customer_screen.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  String _search = '';
  bool _lateOnly = false;

  void _add() {
    final cubit = context.read<CustomersCubit>();
    Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerFormScreen(onSave: cubit.create)));
  }

  Future<void> _open(Customer c) async {
    final repo = context.read<SalesRepository>();
    final user = context.read<UserProfile>();
    final cubit = context.read<CustomersCubit>();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MultiRepositoryProvider(
          providers: [RepositoryProvider.value(value: repo), RepositoryProvider.value(value: user)],
          child: BlocProvider(
            create: (_) => CustomerCubit(repo, c.id)..load(),
            child: const CustomerScreen(),
          ),
        ),
      ),
    );
    cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('العملاء')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('عميل جديد'),
      ),
      body: BlocBuilder<CustomersCubit, ListState<Customer>>(
        builder: (context, state) {
          final cubit = context.read<CustomersCubit>();
          if (state.loading && state.items.isEmpty) return const Center(child: CircularProgressIndicator());
          if (state.error != null && state.items.isEmpty) return ErrorView(message: state.error!, onRetry: cubit.load);
          final q = _search.trim();
          final late = state.items.where((c) => c.lateAmount > 0).length;
          final shown = state.items.where((c) {
            final m = q.isEmpty || c.fullName.contains(q) || (c.phone ?? '').replaceAll(' ', '').contains(q.replaceAll(' ', ''));
            return m && (!_lateOnly || c.lateAmount > 0);
          }).toList();
          return RefreshIndicator(
            onRefresh: cubit.load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
              children: [
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(hintText: 'دوّر بالاسم أو الموبايل', prefixIcon: Icon(Icons.search), isDense: true),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, children: [
                  ChoiceChip(label: Text('الكل (${state.items.length})'), selected: !_lateOnly, onSelected: (_) => setState(() => _lateOnly = false)),
                  ChoiceChip(label: Text('عليهم متأخرات ($late)'), selected: _lateOnly, onSelected: (_) => setState(() => _lateOnly = true)),
                ]),
                const SizedBox(height: 12),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Text('مفيش عملاء هنا', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                  )
                else
                  for (final c in shown) _CustomerCard(customer: c, onTap: () => _open(c)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  final Customer customer;
  final VoidCallback onTap;
  const _CustomerCard({required this.customer, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                child: Text(customer.fullName.characters.first, style: TextStyle(color: scheme.primary, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(child: Text(customer.fullName, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))),
                      const SizedBox(width: 6),
                      if (customer.status != ReviewStatus.approved) StatusChip(customer.status),
                    ]),
                    if ((customer.phone ?? '').isNotEmpty)
                      Text(customer.phone!, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.black54, fontSize: 13)),
                    RejectReasonLine(customer.rejectReason),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(customer.contractsCount == 0 ? 'مفيش عقود' : '${customer.contractsCount} عقد',
                      style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  const SizedBox(height: 4),
                  if (customer.lateAmount > 0)
                    _Pill('متأخر ${formatMoney(customer.lateAmount)}', const Color(0xFFDC2626))
                  else if (customer.contractsCount > 0)
                    const _Pill('منتظم', Color(0xFF16A34A)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  const _Pill(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}
