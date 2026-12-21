import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../application/vault_home_view.dart';
import 'widgets/vault_entry_sheet.dart';
import 'widgets/vault_reversal_sheet.dart';
import 'widgets/vault_transfer_sheet.dart';

/// The Vault home's action entry points:
/// - [addEntry]: the Add entry sheet (every type except the lender types);
/// - [transfer]: the Transfer sheet;
/// - [reverse]: the Reversal sheet for a reversible [VaultItem]
///   ([VaultItem.reversible]; anything else does nothing);
/// - [settings]: Vault settings (`/vault/settings`: accounts, default bank,
///   start date, correct opening capital, categories).
/// - [lenders]: the capital lenders (`/vault/lenders`).
///
/// Compact windows use bottom sheets; wider windows dialogs (max 560), via
/// `showAdaptiveSheet`.
abstract final class VaultEntryPoints {
  static Future<void> addEntry(BuildContext context) =>
      showVaultEntrySheet(context);

  static Future<void> transfer(BuildContext context) =>
      showVaultTransferSheet(context);

  static Future<void> reverse(BuildContext context, VaultItem item) async {
    if (!item.reversible) return;
    await showVaultReversalSheet(context, item);
  }

  static Future<void> settings(BuildContext context) =>
      context.push<void>(AppRoutes.vaultSettings);

  /// The Lenders list (`/vault/lenders`).
  static Future<void> lenders(BuildContext context) =>
      context.push<void>(AppRoutes.vaultLenders);
}
