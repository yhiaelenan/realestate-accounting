import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../features/treasury/data/treasury_repository.dart';
import '../errors.dart';
import 'common.dart';

/// زرار "إلغاء الاعتماد" للمراجع: بيسأل عن السبب، ويلغي، ويرجع true لو نجح
Future<bool> cancelApproval(BuildContext context, {required String table, required String id, required String what}) async {
  final reason = await askRejectReason(
    context,
    title: 'إلغاء اعتماد $what',
    body: 'الحركة مش هتتمسح: هتتحول "مرفوضة" وتطلع من الرصيد، وهيتسجل إنك ألغيتها. المدخل يقدر يصلّحها ويبعتها تاني.',
    hint: 'سبب الإلغاء (مثلًا: اتسجلت مرتين / المبلغ غلط)',
    confirmLabel: 'إلغاء الاعتماد',
    cancelLabel: 'رجوع',
  );
  if (reason == null || !context.mounted) return false;
  try {
    await context.read<TreasuryRepository>().cancelApproval(table, id, reason);
    if (context.mounted) showMessage(context, 'اتلغى الاعتماد ✓');
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, friendlyError(e), error: true);
    return false;
  }
}

/// أيقونة صغيرة للمراجع جنب أي حاجة معتمدة
class CancelApprovalButton extends StatelessWidget {
  final VoidCallback onPressed;
  const CancelApprovalButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'إلغاء الاعتماد',
        visualDensity: VisualDensity.compact,
        onPressed: onPressed,
        icon: const Icon(Icons.undo_rounded, size: 20, color: Color(0xFFDC2626)),
      );
}
