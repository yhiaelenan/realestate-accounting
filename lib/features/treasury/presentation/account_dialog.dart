import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../data/treasury_models.dart';

/// إضافة أو تعديل خزنة/حساب بنك (للمراجع). بيرجع البيانات أو null لو اتلغى
Future<Map<String, dynamic>?> showAccountDialog(BuildContext context, {Account? account}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => _AccountDialog(account: account),
  );
}

class _AccountDialog extends StatefulWidget {
  final Account? account;
  const _AccountDialog({this.account});

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.account?.name);
  late final _opening = TextEditingController(
      text: widget.account == null ? '0' : _fmt(widget.account!.openingBalance));
  late AccountKind _kind = widget.account?.kind ?? AccountKind.cash;
  late bool _active = widget.account?.isActive ?? true;

  static String _fmt(num v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.account != null;
    return AlertDialog(
      title: Text(editing ? 'تعديل ${widget.account!.name}' : 'خزنة أو حساب جديد'),
      content: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SegmentedButton<AccountKind>(
              showSelectedIcon: false,
              segments: [
                for (final k in AccountKind.values)
                  ButtonSegment(value: k, label: Text(k.label), icon: Icon(k.icon, size: 18)),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'الاسم', hintText: 'مثلًا: خزنة المكتب أو بنك مصر'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'مطلوب' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _opening,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'الرصيد الافتتاحي', helperText: 'الفلوس اللي كانت فيها قبل البرنامج'),
              validator: validateAmount,
            ),
            if (editing)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('شغّالة'),
                subtitle: const Text('اقفلها لو مبقتش بتستخدم'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'kind': _kind.name,
              'opening_balance': cleanAmount(_opening.text),
              if (editing) 'is_active': _active,
            });
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
