import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../../../core/widgets/common.dart';
import '../data/sales_models.dart';
import '../data/sales_repository.dart';

/// عقد بيع جديد، أو تعديل عقد لسه متعتمدش
class ContractFormScreen extends StatefulWidget {
  final SalesRepository repo;
  final String customerName;
  final Contract? contract;
  final Future<String?> Function(Map<String, dynamic> data) onSave;

  const ContractFormScreen({
    super.key,
    required this.repo,
    required this.customerName,
    this.contract,
    required this.onSave,
  });

  @override
  State<ContractFormScreen> createState() => _ContractFormScreenState();
}

class _ContractFormScreenState extends State<ContractFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _price = TextEditingController(text: _fmt(widget.contract?.totalPrice));
  late final _down = TextEditingController(text: _fmt(widget.contract?.downPayment) ?? '0');
  late final _count = TextEditingController(text: '${widget.contract?.installmentsCount ?? 12}');
  late final _notes = TextEditingController(text: widget.contract?.notes);
  late PayFrequency _frequency = widget.contract?.frequency ?? PayFrequency.monthly;
  late DateTime _contractDate = widget.contract?.contractDate ?? _today();
  late DateTime _firstDue = widget.contract?.firstDueDate ?? DateTime(_today().year, _today().month + 1, 1);
  late String? _unitId = widget.contract?.unitId;
  List<AvailableUnit>? _units;
  String? _loadError;
  bool _saving = false;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static String? _fmt(num? v) => v == null ? null : (v % 1 == 0 ? v.toInt().toString() : v.toString());

  @override
  void initState() {
    super.initState();
    _loadUnits();
    for (final c in [_price, _down, _count]) {
      c.addListener(() => setState(() {}));
    }
  }

  Future<void> _loadUnits() async {
    try {
      final list = await widget.repo.fetchAvailableUnits();
      // في التعديل، الوحدة الحالية محجوزة للعقد ده: نضيفها للقايمة
      final c = widget.contract;
      if (c != null && !list.any((u) => u.id == c.unitId)) {
        list.insert(0, AvailableUnit(id: c.unitId, title: c.unitTitle ?? 'الوحدة الحالية', projectName: c.projectName ?? '', price: c.totalPrice));
      }
      setState(() => _units = list);
    } catch (e) {
      setState(() => _loadError = 'مقدرتش أجيب الوحدات المتاحة');
    }
  }

  @override
  void dispose() {
    for (final c in [_price, _down, _count, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  num? get _priceN => num.tryParse(cleanAmount(_price.text));
  num? get _downN => num.tryParse(cleanAmount(_down.text));
  int? get _countN => int.tryParse(_count.text.trim());

  String get _preview {
    final p = _priceN, d = _downN, n = _countN;
    if (p == null || d == null || n == null) return 'اكتب السعر والمقدم وعدد الأقساط';
    if (d > p) return 'المقدم أكبر من السعر';
    if (n == 0) return d == p ? 'كاش: المبلغ كله مقدم' : 'لو مفيش أقساط لازم المقدم يساوي السعر';
    final each = ((p - d) / n * 100).floor() / 100;
    final last = DateTime(_firstDue.year, _firstDue.month + _frequency.months * (n - 1), _firstDue.day);
    return '$n قسط ${_frequency.label} × ${formatMoney(each)}\n'
        'من ${formatDate(_firstDue)} لحد ${formatDate(last)}';
  }

  Future<void> _pickDate(bool contractDate) async {
    final initial = contractDate ? _contractDate : _firstDue;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() => contractDate ? _contractDate = picked : _firstDue = picked);
  }

  Future<void> _save() async {
    if (_unitId == null) {
      showMessage(context, 'اختار الوحدة', error: true);
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final p = _priceN!, d = _downN!, n = _countN!;
    if (d > p) {
      showMessage(context, 'المقدم أكبر من سعر البيع', error: true);
      return;
    }
    if (n == 0 && d != p) {
      showMessage(context, 'لو مفيش أقساط لازم المقدم يساوي السعر', error: true);
      return;
    }
    setState(() => _saving = true);
    final error = await widget.onSave({
      'unit_id': _unitId,
      'total_price': cleanAmount(_price.text),
      'down_payment': cleanAmount(_down.text),
      'installments_count': n,
      'frequency': _frequency.name,
      'contract_date': dbDate(_contractDate),
      'first_due_date': dbDate(_firstDue),
      'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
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
    final editing = widget.contract != null;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'تعديل العقد' : 'عقد بيع جديد')),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            InfoLine(Icons.person_outline, 'العميل: ${widget.customerName}'),
            const SizedBox(height: 14),
            if (_loadError != null)
              Text(_loadError!, style: const TextStyle(color: Colors.red))
            else if (_units == null)
              const LinearProgressIndicator()
            else if (_units!.isEmpty)
              const Text('مفيش وحدات متاحة ومعتمدة دلوقتي', style: TextStyle(color: Colors.black54))
            else
              DropdownButtonFormField<String>(
                initialValue: _unitId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'الوحدة (المتاحة بس)', prefixIcon: Icon(Icons.home_work_outlined)),
                items: [
                  for (final u in _units!)
                    DropdownMenuItem(value: u.id, child: Text('${u.projectName} • ${u.title}', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  final u = _units!.firstWhere((x) => x.id == v);
                  setState(() {
                    _unitId = v;
                    if (_price.text.trim().isEmpty || !editing) _price.text = _fmt(u.price)!;
                  });
                },
              ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'سعر البيع'),
                  validator: (v) => validateAmount(v, allowZero: false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _down,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'المقدم'),
                  validator: validateAmount,
                ),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _count,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'عدد الأقساط'),
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return n == null || n < 0 || n > 600 ? 'من 0 لـ 600' : null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: () => _pickDate(false),
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text('أول قسط\n${formatDate(_firstDue)}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            const Text('نظام الأقساط', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SegmentedButton<PayFrequency>(
              showSelectedIcon: false,
              segments: [for (final f in PayFrequency.values) ButtonSegment(value: f, label: Text(f.label))],
              selected: {_frequency},
              onSelectionChanged: (s) => setState(() => _frequency = s.first),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => _pickDate(true),
              icon: const Icon(Icons.edit_calendar_outlined, size: 18),
              label: Text('تاريخ العقد: ${formatDate(_contractDate)}'),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: scheme.primaryContainer.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('جدول الأقساط هيتعمل لوحده بعد الاعتماد', style: TextStyle(fontWeight: FontWeight.bold, color: scheme.primary)),
                  const SizedBox(height: 4),
                  Text(_preview, style: const TextStyle(height: 1.6)),
                ],
              ),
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
                  : Text(editing ? 'حفظ التعديل' : 'حفظ العقد'),
            ),
          ],
        ),
      ),
    );
  }
}
