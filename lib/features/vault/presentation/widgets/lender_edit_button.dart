import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../domain/models/models.dart';
import 'lender_form_sheet.dart';

/// "Edit lender" (name, phone, rate): opens the lender form.
class LenderEditButton extends StatelessWidget {
  const LenderEditButton({required this.lender, super.key});

  final VaultLender lender;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey<String>('lender_edit'),
    tooltip: 'Edit lender',
    icon: const Icon(Icons.edit_outlined),
    onPressed: () => unawaited(showLenderFormSheet(context, lender: lender)),
  );
}
