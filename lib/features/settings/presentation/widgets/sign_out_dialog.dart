import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/settings_providers.dart';

/// Asks "Sign out?" and signs out on confirm (the More hub's Sign out row).
Future<void> confirmSignOut(BuildContext context, WidgetRef ref) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (BuildContext d) => AlertDialog(
      key: const ValueKey<String>('sign_out_dialog'),
      title: const Text('Sign out?'),
      content: const Text(
        'Reminders on this phone stop until you sign in again. Your MPIN '
        'stays on this phone.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(d).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('sign_out_confirm'),
          onPressed: () => Navigator.of(d).pop(true),
          child: const Text('Sign out'),
        ),
      ],
    ),
  );
  if (ok ?? false) await ref.read(settingsActionsProvider).signOut();
}
