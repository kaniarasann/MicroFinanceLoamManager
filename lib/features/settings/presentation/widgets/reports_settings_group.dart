import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../domain/models/enums.dart';
import '../../../company/application/company_providers.dart';
import 'settings_group.dart';
import 'settings_tile.dart';

/// Reports (Sprint 9d): owners only. Collectors see nothing here.
class ReportsSettingsGroup extends ConsumerWidget {
  const ReportsSettingsGroup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(currentRoleProvider) != Role.owner) {
      return const SizedBox.shrink();
    }
    return SettingsGroup(
      title: 'Reports',
      children: <Widget>[
        SettingsTile(
          key: const ValueKey<String>('settings_reports'),
          icon: Icons.summarize_outlined,
          title: 'Reports',
          subtitle: 'Export any period as PDF or Excel',
          onTap: () => unawaited(context.push<void>(AppRoutes.reports)),
        ),
      ],
    );
  }
}
