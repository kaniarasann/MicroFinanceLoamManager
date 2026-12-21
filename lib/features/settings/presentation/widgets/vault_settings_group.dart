import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import 'settings_group.dart';
import 'settings_tile.dart';

/// Vault (2026-12-17 run): owners only (A-1). Collectors see nothing here.
/// Reads only the company doc (`vaultEnabled`), so no Vault listener is
/// attached until the Vault is opened.
class VaultSettingsGroup extends ConsumerWidget {
  const VaultSettingsGroup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(currentRoleProvider) != Role.owner) {
      return const SizedBox.shrink();
    }
    final enabled = ref.watch(
      activeCompanyProvider.select(
        (AsyncValue<Company?> c) => c.value?.vaultEnabled ?? false,
      ),
    );
    return SettingsGroup(
      title: 'Vault',
      children: <Widget>[
        SettingsTile(
          key: const ValueKey<String>('settings_vault'),
          icon: Icons.account_balance_outlined,
          title: enabled ? 'Vault' : 'Set up Vault',
          subtitle: enabled
              ? 'Cash in hand, accounts and money in and out'
              : 'Track cash in hand and bank balances by financial year',
          onTap: () => unawaited(context.push<void>(AppRoutes.vault)),
        ),
      ],
    );
  }
}
