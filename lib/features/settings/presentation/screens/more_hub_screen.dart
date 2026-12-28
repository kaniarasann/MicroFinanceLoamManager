import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/activity/activity_feed.dart';
import '../../../../domain/models/models.dart';
import '../../../activity/application/activity_providers.dart';
import '../../../company/application/company_providers.dart';
import '../../../company/presentation/widgets/company_switcher_sheet.dart';
import '../../../vault/application/vault_providers.dart';
import '../../application/settings_providers.dart';
import '../widgets/sign_out_dialog.dart';
import '../widgets/company_name_dialog.dart';
import '../widgets/profile_card.dart';
import '../widgets/settings_group.dart';
import '../widgets/settings_tile.dart';
import '../widgets/sync_status_card.dart';
import 'settings_screen.dart';

/// The More tab (`/home?tab=more`, alias `?tab=settings`; IA §4): the
/// profile card and sync row, then Business (owners only), Team & company
/// and Account. Every row pushes a full page or opens a sheet; nothing is
/// edited in place.
///
/// Collectors never build the Business section, so no owner-only provider
/// (Vault, activity) is watched for them.
class MoreHubScreen extends ConsumerWidget {
  const MoreHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    void push(String route) => unawaited(context.push<void>(route));

    return SingleChildScrollView(
      key: const ValueKey<String>('more_hub'),
      padding: AppInsets.pageBody,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.hubMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const ProfileCard(),
              const SizedBox(height: AppSpacing.md),
              SyncStatusCard(
                key: const ValueKey<String>('more_sync'),
                onTap: () =>
                    push(AppRoutes.appSettingsAt(SettingsScreen.syncSection)),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (isOwner) const _BusinessGroup(),
              const _TeamGroup(),
              SettingsGroup(
                title: 'Account',
                children: <Widget>[
                  SettingsTile(
                    key: const ValueKey<String>('more_notifications'),
                    icon: Icons.notifications_active_outlined,
                    title: 'Notifications & reminders',
                    subtitle: 'Local notifications on this phone',
                    onTap: () => push(
                      AppRoutes.appSettingsAt(
                        SettingsScreen.notificationsSection,
                      ),
                    ),
                  ),
                  SettingsTile(
                    key: const ValueKey<String>('more_app_settings'),
                    icon: Icons.tune,
                    title: 'App settings',
                    onTap: () => push(AppRoutes.appSettings),
                  ),
                  SettingsTile(
                    key: const ValueKey<String>('more_change_mpin'),
                    icon: Icons.lock_outline,
                    title: 'Change MPIN',
                    onTap: () => push(AppRoutes.changeMpin),
                  ),
                  SettingsTile(
                    key: const ValueKey<String>('more_legal'),
                    icon: Icons.gavel_outlined,
                    title: 'Legal',
                    onTap: () => unawaited(_showLegal(context)),
                  ),
                  SettingsTile(
                    key: const ValueKey<String>('more_sign_out'),
                    icon: Icons.logout,
                    title: 'Sign out',
                    onTap: () => unawaited(confirmSignOut(context, ref)),
                  ),
                  SettingsTile(
                    key: const ValueKey<String>('more_delete_account'),
                    icon: Icons.delete_outline,
                    title: 'Delete account',
                    destructive: true,
                    onTap: () => push(AppRoutes.deleteAccount),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Legal sheet: privacy policy, terms of service, the app version.
  static Future<void> _showLegal(BuildContext context) {
    final router = GoRouter.of(context);
    return showAdaptiveSheet<void>(
      context,
      (BuildContext sheet) => Column(
        key: const ValueKey<String>('more_legal_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('Legal', style: AppTextStyles.headlineSm),
          const SizedBox(height: AppSpacing.sm),
          for (final (String key, IconData icon, String title, String route)
              in <(String, IconData, String, String)>[
                (
                  'more_privacy',
                  Icons.privacy_tip_outlined,
                  'Privacy policy',
                  AppRoutes.privacy,
                ),
                (
                  'more_terms',
                  Icons.gavel_outlined,
                  'Terms of service',
                  AppRoutes.terms,
                ),
              ])
            SettingsTile(
              key: ValueKey<String>(key),
              icon: icon,
              title: title,
              onTap: () {
                Navigator.of(sheet).pop();
                unawaited(router.push<void>(route));
              },
            ),
          const _VersionLine(),
        ],
      ),
    );
  }
}

/// "Nordic Ledger · Version 1.2.3" under the Legal sheet's rows.
class _VersionLine extends ConsumerWidget {
  const _VersionLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider).value ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Text(
        version.isEmpty ? 'Nordic Ledger' : 'Nordic Ledger · Version $version',
        key: const ValueKey<String>('more_version'),
        textAlign: TextAlign.center,
        style: AppTextStyles.bodyMdTabular.copyWith(
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

/// Business: Vault, Reports, Activity. Built for owners only, so the Vault
/// flag and the unread count are never watched for a collector.
class _BusinessGroup extends ConsumerWidget {
  const _BusinessGroup();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Same gate as the Vault providers (owner only).
    final vaultReadable = ref.watch(vaultReadableProvider);
    final vaultEnabled = ref.watch(
      activeCompanyProvider.select(
        (AsyncValue<Company?> c) => c.value?.vaultEnabled ?? false,
      ),
    );
    // Total across accounts: the same keepAlive balances the Today Vault card
    // watches; only read once the Vault is set up.
    final total = vaultReadable && vaultEnabled
        ? ref.watch(vaultBalancesProvider).value?.total
        : null;
    final unread = ref.watch(unreadActivityCountProvider);
    return SettingsGroup(
      title: 'Business',
      children: <Widget>[
        if (vaultReadable)
          SettingsTile(
            key: const ValueKey<String>('more_vault'),
            icon: Icons.account_balance_outlined,
            title: vaultEnabled ? 'Vault' : 'Set up Vault',
            subtitle: vaultEnabled
                ? (total == null
                      ? null
                      : 'Total across accounts ${formatInr(total)}')
                : 'Track cash and bank balances by financial year',
            tabularSubtitle: true,
            onTap: () => unawaited(context.push<void>(AppRoutes.vault)),
          ),
        SettingsTile(
          key: const ValueKey<String>('more_reports'),
          icon: Icons.bar_chart,
          title: 'Reports',
          onTap: () => unawaited(context.push<void>(AppRoutes.reports)),
        ),
        SettingsTile(
          key: const ValueKey<String>('more_activity'),
          icon: Icons.history,
          title: 'Activity',
          trailing: unread == 0
              ? null
              : Semantics(
                  label: '${activityBadgeLabel(unread)} new',
                  excludeSemantics: true,
                  child: StatusPill(
                    key: const ValueKey<String>('more_activity_unread'),
                    label: activityBadgeLabel(unread),
                    kind: StatusKind.info,
                  ),
                ),
          onTap: () => unawaited(context.push<void>(AppRoutes.activity)),
        ),
      ],
    );
  }
}

/// Team & company: Members (owners manage, collectors read), Company
/// settings (owner sheet: rename, join, register) and Switch company (the
/// switcher sheet, which also offers Join and Register to everyone).
class _TeamGroup extends ConsumerWidget {
  const _TeamGroup();

  Future<void> _companySheet(BuildContext context, String name) async {
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final picked = await showAdaptiveSheet<String>(
      context,
      (BuildContext sheet) => Column(
        key: const ValueKey<String>('more_company_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('Company settings', style: AppTextStyles.headlineSm),
          const SizedBox(height: AppSpacing.sm),
          SettingsTile(
            key: const ValueKey<String>('more_company_rename'),
            padding: AppInsets.listRow,
            icon: Icons.edit_outlined,
            title: 'Rename company',
            subtitle: name,
            onTap: () => Navigator.of(sheet).pop('rename'),
          ),
          SettingsTile(
            key: const ValueKey<String>('more_company_join'),
            padding: AppInsets.listRow,
            icon: Icons.group_add_outlined,
            title: 'Join with a code',
            onTap: () => Navigator.of(sheet).pop(AppRoutes.onboardingJoin),
          ),
          SettingsTile(
            key: const ValueKey<String>('more_company_register'),
            padding: AppInsets.listRow,
            icon: Icons.add_business_outlined,
            title: 'Register a new company',
            onTap: () => Navigator.of(sheet).pop(AppRoutes.onboardingRegister),
          ),
        ],
      ),
    );
    if (picked == null || !context.mounted) return;
    if (picked != 'rename') {
      unawaited(router.push<void>(picked));
      return;
    }
    if (await showCompanyNameDialog(context, name)) {
      messenger.showSnackBar(const SnackBar(content: Text('Company renamed')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(activeCompanyNameProvider) ?? '';
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;

    return SettingsGroup(
      title: 'Team & company',
      children: <Widget>[
        SettingsTile(
          key: const ValueKey<String>('more_members'),
          icon: Icons.group_outlined,
          title: isOwner ? 'Members & invites' : 'Members',
          subtitle: isOwner ? null : 'View only',
          onTap: () => unawaited(context.push<void>(AppRoutes.members)),
        ),
        if (isOwner)
          SettingsTile(
            key: const ValueKey<String>('more_company_settings'),
            icon: Icons.settings_outlined,
            title: 'Company settings',
            onTap: () => unawaited(_companySheet(context, name)),
          ),
        SettingsTile(
          key: const ValueKey<String>('more_switch_company'),
          icon: Icons.swap_horiz,
          title: 'Switch company',
          trailing: name.isEmpty
              ? null
              : Text(
                  name,
                  key: const ValueKey<String>('more_company_name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppTextStyles.bodyMd.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
          onTap: () => unawaited(showCompanySwitcher(context)),
        ),
      ],
    );
  }
}
