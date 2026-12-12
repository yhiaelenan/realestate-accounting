import 'package:flutter/material.dart';

import '../../../core/widgets/common.dart';
import '../data/party_models.dart';

/// إضافة أو تعديل مقاول/مورد
class PartyFormScreen extends StatefulWidget {
  final Party? party;
  final PartyKind? initialKind;
  final Future<String?> Function(Map<String, dynamic>) onSave;
  const PartyFormScreen({super.key, this.party, this.initialKind, required this.onSave});

  @override
  State<PartyFormScreen> createState() => _PartyFormScreenState();
}

class _PartyFormScreenState extends State<PartyFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late PartyKind _kind = widget.party?.kind ?? widget.initialKind ?? PartyKind.contractor;
  late final _name = TextEditingController(text: widget.party?.name);
  late final _phone = TextEditingController(text: widget.party?.phone);
  late final _specialty = TextEditingController(text: widget.party?.specialty);
  late final _notes = TextEditingController(text: widget.party?.notes);
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _specialty, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final error = await widget.onSave({
      'kind': _kind.name,
      'name': _name.text.trim(),
      'phone': _opt(_phone),
      'specialty': _opt(_specialty),
      'notes': _opt(_notes),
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
    final suggestions = _kind == PartyKind.contractor ? contractorSpecialties : supplierSpecialties;
    return Scaffold(
      appBar: AppBar(title: Text(widget.party == null ? 'إضافة ${_kind.label}' : 'تعديل ${widget.party!.name}')),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<PartyKind>(
              showSelectedIcon: false,
              segments: [for (final k in PartyKind.values) ButtonSegment(value: k, label: Text(k.label), icon: Icon(k.icon, size: 18))],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: 'اسم ال${_kind.label}', prefixIcon: const Icon(Icons.badge_outlined)),
              validator: (v) => (v ?? '').trim().isEmpty ? 'مطلوب' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'الموبايل', prefixIcon: Icon(Icons.phone_outlined)),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _specialty,
              decoration: const InputDecoration(labelText: 'التخصص', prefixIcon: Icon(Icons.sell_outlined)),
            ),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 2, children: [
              for (final s in suggestions)
                ActionChip(
                  label: Text(s, style: const TextStyle(fontSize: 12.5)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _specialty.text = s),
                ),
            ]),
            const SizedBox(height: 12),
            TextFormField(controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)')),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }
}
