import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../../../core/widgets/common.dart';
import '../data/unit.dart';

class UnitFormScreen extends StatefulWidget {
  final Unit? unit;
  final Future<String?> Function(Map<String, dynamic> data) onSave;

  const UnitFormScreen({super.key, this.unit, required this.onSave});

  @override
  State<UnitFormScreen> createState() => _UnitFormScreenState();
}

class _UnitFormScreenState extends State<UnitFormScreen> {
  static const _types = ['شقة', 'دوبلكس', 'محل', 'مكتب', 'فيلا', 'أرض', 'جراج'];

  final _formKey = GlobalKey<FormState>();
  late final _building = TextEditingController(text: widget.unit?.building);
  late final _floor = TextEditingController(text: widget.unit?.floor);
  late final _number = TextEditingController(text: widget.unit?.unitNumber);
  late final _area = TextEditingController(
      text: widget.unit == null ? '' : '${widget.unit!.area}');
  late final _price = TextEditingController(
      text: widget.unit == null ? '' : '${widget.unit!.price}');
  late final _notes = TextEditingController(text: widget.unit?.notes);
  late String _type = _types.contains(widget.unit?.unitType)
      ? widget.unit!.unitType
      : _types.first;
  late SaleState _saleState = widget.unit?.saleState ?? SaleState.available;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_building, _floor, _number, _area, _price, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _orNull(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final error = await widget.onSave({
      'building': _orNull(_building),
      'floor': _orNull(_floor),
      'unit_number': _number.text.trim(),
      'unit_type': _type,
      // المبالغ بتتبعت نص علشان قاعدة البيانات تحفظها بالظبط من غير كسور double
      'area': cleanAmount(_area.text),
      'price': cleanAmount(_price.text),
      'sale_state': _saleState.name,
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
    final editing = widget.unit != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'تعديل الوحدة' : 'وحدة جديدة')),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(
                labelText: 'نوع الوحدة',
                prefixIcon: Icon(Icons.home_work_outlined),
              ),
              items: [
                for (final t in _types) DropdownMenuItem(value: t, child: Text(t)),
              ],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _building,
                    decoration: const InputDecoration(labelText: 'العمارة'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _floor,
                    decoration: const InputDecoration(labelText: 'الدور'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _number,
                    decoration: const InputDecoration(labelText: 'رقم الوحدة'),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'مطلوب' : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _area,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'المساحة (م²)',
                prefixIcon: Icon(Icons.square_foot_outlined),
              ),
              validator: (v) => validateAmount(v, allowZero: false),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'السعر (ج.م)',
                prefixIcon: Icon(Icons.payments_outlined),
              ),
              validator: validateAmount,
            ),
            const SizedBox(height: 14),
            const Text('حالة البيع', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SegmentedButton<SaleState>(
              segments: [
                for (final s in SaleState.values)
                  ButtonSegment(value: s, label: Text(s.label)),
              ],
              selected: {_saleState},
              onSelectionChanged: (s) => setState(() => _saleState = s.first),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _notes,
              maxLines: 2,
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
