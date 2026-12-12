import 'package:flutter/material.dart';

import '../../../core/widgets/common.dart';
import '../data/sales_models.dart';

class CustomerFormScreen extends StatefulWidget {
  final Customer? customer;
  final Future<String?> Function(Map<String, dynamic> data) onSave;
  const CustomerFormScreen({super.key, this.customer, required this.onSave});

  @override
  State<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends State<CustomerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.customer?.fullName);
  late final _phone = TextEditingController(text: widget.customer?.phone);
  late final _nid = TextEditingController(text: widget.customer?.nationalId);
  late final _address = TextEditingController(text: widget.customer?.address);
  late final _notes = TextEditingController(text: widget.customer?.notes);
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _nid, _address, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _orNull(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final error = await widget.onSave({
      'full_name': _name.text.trim(),
      'phone': _orNull(_phone),
      'national_id': _orNull(_nid),
      'address': _orNull(_address),
      'notes': _orNull(_notes),
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      showMessage(context, error, error: true);
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.customer != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'تعديل العميل' : 'عميل جديد')),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'الاسم بالكامل', prefixIcon: Icon(Icons.person_outline)),
              validator: (v) => (v ?? '').trim().isEmpty ? 'مطلوب' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'الموبايل', prefixIcon: Icon(Icons.phone_outlined)),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nid,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'الرقم القومي (اختياري)', prefixIcon: Icon(Icons.badge_outlined)),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty) return null;
                return RegExp(r'^\d{14}$').hasMatch(t) ? null : 'الرقم القومي 14 رقم';
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _address,
              decoration: const InputDecoration(labelText: 'العنوان', prefixIcon: Icon(Icons.home_outlined)),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _notes,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'ملاحظات', prefixIcon: Icon(Icons.notes_outlined)),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(editing ? 'حفظ التعديل' : 'إضافة'),
            ),
          ],
        ),
      ),
    );
  }
}
