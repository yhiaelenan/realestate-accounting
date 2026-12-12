import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/formatters.dart';
import '../../../core/review_status.dart';
import '../../../core/widgets/common.dart';
import '../../projects/data/project.dart';
import '../../projects/data/projects_repository.dart';
import '../../sales/data/sales_models.dart' show dbDate, formatDate;
import '../data/party_models.dart';

/// مستخلص مقاول أو فاتورة مورد
class ClaimFormScreen extends StatefulWidget {
  final PartyKind kind;
  final String partyName;
  final Claim? claim;
  final Future<String?> Function(Map<String, dynamic>) onSave;
  const ClaimFormScreen({super.key, required this.kind, required this.partyName, this.claim, required this.onSave});

  @override
  State<ClaimFormScreen> createState() => _ClaimFormScreenState();
}

class _ClaimFormScreenState extends State<ClaimFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _no = TextEditingController(text: widget.claim?.claimNo);
  late final _gross = TextEditingController(text: widget.claim == null ? '' : _fmt(widget.claim!.grossAmount));
  late final _deductions = TextEditingController(text: widget.claim == null ? '0' : _fmt(widget.claim!.deductions));
  late final _description = TextEditingController(text: widget.claim?.description);
  late DateTime _date = widget.claim?.date ?? DateTime.now();
  late String? _project = widget.claim?.projectId;
  List<Project> _projects = const [];
  bool _saving = false;

  static String _fmt(num v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  num _val(TextEditingController c) => num.tryParse(cleanAmount(c.text)) ?? 0;

  @override
  void initState() {
    super.initState();
    context.read<ProjectsRepository>().fetchProjects().then((list) {
      if (mounted) setState(() => _projects = list.where((p) => p.status == ReviewStatus.approved).toList());
    }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [_no, _gross, _deductions, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final error = await widget.onSave({
      'claim_no': _no.text.trim().isEmpty ? null : _no.text.trim(),
      'claim_date': dbDate(_date),
      'project_id': _project,
      'gross_amount': cleanAmount(_gross.text),
      'deductions': cleanAmount(_deductions.text),
      'description': _description.text.trim().isEmpty ? null : _description.text.trim(),
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      showMessage(context, error, error: true);
    } else {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.kind.claimLabel;
    final net = _val(_gross) - _val(_deductions);
    final contractor = widget.kind == PartyKind.contractor;
    return Scaffold(
      appBar: AppBar(title: Text(widget.claim == null ? '$label جديد${contractor ? '' : 'ة'} • ${widget.partyName}' : 'تعديل ال$label')),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        onChanged: () => setState(() {}),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _no,
                  decoration: InputDecoration(labelText: 'رقم ال$label', prefixIcon: const Icon(Icons.tag)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2015), lastDate: DateTime.now().add(const Duration(days: 365)));
                    if (d != null) setState(() => _date = d);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'التاريخ', prefixIcon: Icon(Icons.event_outlined)),
                    child: Text(formatDate(_date)),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              key: ValueKey(_projects.length),
              initialValue: _projects.any((p) => p.id == _project) ? _project : null,
              decoration: const InputDecoration(labelText: 'المشروع', prefixIcon: Icon(Icons.apartment_outlined)),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('عام (مش على مشروع معيّن)')),
                for (final p in _projects) DropdownMenuItem<String?>(value: p.id, child: Text(p.name)),
              ],
              onChanged: (v) => setState(() => _project = v),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _description,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'البيان',
                hintText: contractor ? 'مثلًا: صب سقف الدور الخامس' : 'مثلًا: 12 طن حديد 16 مم',
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? 'اكتب ال$label عن إيه' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _gross,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'إجمالي القيمة', prefixIcon: Icon(Icons.payments_outlined)),
              validator: (v) => validateAmount(v, allowZero: false),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _deductions,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: contractor ? 'خصومات وتأمين أعمال' : 'خصم',
                prefixIcon: const Icon(Icons.remove_circle_outline),
              ),
              validator: (v) {
                final e = validateAmount(v);
                if (e != null) return e;
                return _val(_deductions) > _val(_gross) ? 'الخصم أكبر من القيمة' : null;
              },
            ),
            const SizedBox(height: 12),
            Card(
              color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5),
              child: ListTile(
                title: const Text('الصافي المستحق'),
                trailing: Text(formatMoney(net < 0 ? 0 : net), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text('حفظ ال$label'),
            ),
          ],
        ),
      ),
    );
  }
}
