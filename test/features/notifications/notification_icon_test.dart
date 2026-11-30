import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/domain/ledger/notification_plan.dart';
import 'package:nordic_ledger/features/notifications/data/local_notification_gateway.dart';

/// Sprint 9: notifications use the monochrome ledger glyph, never the
/// launcher icon (which showed as the Flutter logo before).
void main() {
  test('every channel uses the ic_stat_ledger small icon, tinted navy', () {
    expect(NotificationChannels.smallIcon, 'ic_stat_ledger');
    for (final kind in NotificationKind.values) {
      final AndroidNotificationDetails d = NotificationChannels.of(kind);
      expect(d.icon, 'ic_stat_ledger', reason: '$kind');
      expect(d.color, AppColors.primary, reason: '$kind');
    }
  });

  test('the drawable exists, is a white vector and is kept by shrinking', () {
    final drawable = File(
      'android/app/src/main/res/drawable/ic_stat_ledger.xml',
    ).readAsStringSync();
    expect(drawable, contains('<vector'));
    final fills = RegExp(
      r'android:fillColor="([^"]+)"',
    ).allMatches(drawable).map((m) => m.group(1)).toSet();
    expect(fills, <String>{'#FFFFFFFF'});

    final keep = File(
      'android/app/src/main/res/raw/keep.xml',
    ).readAsStringSync();
    expect(keep, contains('@drawable/ic_stat_ledger'));
  });
}
