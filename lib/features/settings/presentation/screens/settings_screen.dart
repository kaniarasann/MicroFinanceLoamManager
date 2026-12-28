import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../widgets/about_settings_group.dart';
import '../widgets/notification_settings_group.dart';
import '../widgets/security_settings_group.dart';
import '../widgets/sync_status_card.dart';

/// App settings (`/settings/app`), pushed from the More hub (IA §4): sync
/// status, collection notifications, security (biometric, auto-lock) and
/// about. The profile, company, team, Business and account rows live on
/// the More hub, not here.
///
/// One column on phones; on expanded windows two columns (sync and
/// notifications | security and about). [section] ([notificationsSection]
/// or [syncSection]) scrolls that group into view on open.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({this.section, super.key});

  /// `?section=` of `/settings/app`, or null for the top.
  final String? section;

  /// The collection notifications group.
  static const String notificationsSection = 'notifications';

  /// The sync status card.
  static const String syncSection = 'sync';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final GlobalKey _notifications = GlobalKey(debugLabel: 'notifications');
  final GlobalKey _sync = GlobalKey(debugLabel: 'sync');

  @override
  void initState() {
    super.initState();
    final target = switch (widget.section) {
      SettingsScreen.notificationsSection => _notifications,
      SettingsScreen.syncSection => _sync,
      _ => null,
    };
    if (target == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = target.currentContext;
      if (ctx == null || !ctx.mounted) return;
      unawaited(Scrollable.ensureVisible(ctx));
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = WindowSize.of(context);
    final left = <Widget>[
      KeyedSubtree(key: _sync, child: const SyncStatusCard()),
      const SizedBox(height: AppSpacing.lg),
      KeyedSubtree(
        key: _notifications,
        child: const NotificationSettingsGroup(),
      ),
    ];
    const right = <Widget>[SecuritySettingsGroup(), AboutSettingsGroup()];

    return Scaffold(
      appBar: AppBar(title: const Text('App settings')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          key: const ValueKey<String>('settings'),
          padding: AppInsets.pageBody.add(
            EdgeInsets.symmetric(horizontal: size.margin),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: WindowSize.maxContentWidth,
              ),
              child: size.isExpanded
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: left,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.lg),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: right,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[...left, ...right],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
