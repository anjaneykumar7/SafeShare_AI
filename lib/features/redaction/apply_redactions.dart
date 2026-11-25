import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../core/widgets/common.dart';
import '../scanning/scan_session_cubit.dart';

/// Burns redactions with a blocking progress dialog, then opens [next]
/// (Export by default; pass null to stay on the current screen).
Future<void> applyRedactionsAndContinue(BuildContext context, {String? next = Routes.export}) async {
  final cubit = context.read<ScanSessionCubit>();
  final status = ValueNotifier<String>('Preparing…');
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(width: 18),
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: status,
                builder: (_, v, _) => Text(v),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  try {
    final out = await cubit.applyRedactions(onStatus: (s) => status.value = s);
    navigator.pop();
    if (!context.mounted) return;
    if (out == null) {
      showSnack(context, 'Nothing to apply yet.');
      return;
    }
    if (next != null) context.push(next);
  } catch (e) {
    navigator.pop();
    if (context.mounted) showSnack(context, 'Redaction failed: $e');
  } finally {
    status.dispose();
  }
}
