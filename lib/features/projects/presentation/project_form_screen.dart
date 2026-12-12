import 'package:flutter/material.dart';

import '../../../core/widgets/common.dart';
import '../data/project.dart';

/// شاشة إضافة/تعديل مشروع.
/// onSave بترجع null لو الحفظ نجح، أو رسالة خطأ.
class ProjectFormScreen extends StatefulWidget {
  final Project? project;
  final Future<String?> Function(Map<String, dynamic> data) onSave;

  const ProjectFormScreen({super.key, this.project, required this.onSave});

  @override
  State<ProjectFormScreen> createState() => _ProjectFormScreenState();
}

class _ProjectFormScreenState extends State<ProjectFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.project?.name);
  late final _location = TextEditingController(text: widget.project?.location);
  late final _notes = TextEditingController(text: widget.project?.notes);
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _location.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _orNull(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final error = await widget.onSave({
      'name': _name.text.trim(),
      'location': _orNull(_location),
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
    final editing = widget.project != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'تعديل المشروع' : 'مشروع جديد')),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'اسم المشروع',
                prefixIcon: Icon(Icons.apartment_outlined),
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? 'مطلوب' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _location,
              decoration: const InputDecoration(
                labelText: 'الموقع',
                prefixIcon: Icon(Icons.place_outlined),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _notes,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'ملاحظات',
                prefixIcon: Icon(Icons.notes_outlined),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(editing ? 'حفظ التعديل' : 'إضافة'),
            ),
          ],
        ),
      ),
    );
  }
}
