import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/widgets/status_pill.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/activity/presentation/activity_visuals.dart';

/// Sprint 12 (Task 6): the promise entries' feed pill (icon + label + tone).
void main() {
  test('promise recorded: handshake, amber; withdrawn: navy', () {
    expect(
      activityTypeIcon(ActivityType.promiseRecorded),
      Icons.handshake_outlined,
    );
    expect(
      activityTypeIcon(ActivityType.promiseWithdrawn),
      Icons.event_busy_outlined,
    );
    final rec = activityTypePill(ActivityType.promiseRecorded);
    expect(rec.label, 'Promise recorded');
    expect(rec.kind, StatusKind.upcoming);
    final wd = activityTypePill(ActivityType.promiseWithdrawn);
    expect(wd.label, 'Promise withdrawn');
    expect(wd.kind, StatusKind.info);
  });
}
