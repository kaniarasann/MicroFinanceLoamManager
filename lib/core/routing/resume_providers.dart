import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/auth/application/lock_controller.dart';
import '../../features/auth/application/session_controller.dart';
import '../../features/company/application/company_providers.dart';
import 'resume_point.dart';

part 'resume_providers.g.dart';

/// The screen to return to after an auto-lock (see [ResumePoint]). Saved by
/// the router when the session goes unlocked → locked, cleared on sign-out
/// and consumed by the root widget once the unlock lands.
@Riverpod(keepAlive: true)
class ResumePointStore extends _$ResumePointStore {
  @override
  ResumePoint? build() => null;

  void save(ResumePoint? point) => state = point;

  void clear() => state = null;

  /// Returns the saved point and clears it.
  ResumePoint? consume() {
    final s = state;
    state = null;
    return s;
  }
}

/// The shell's current tab (`?tab=` name). A plain holder, not state: the
/// shell writes it as the tab changes, the router reads it when the app
/// locks. Nothing rebuilds on it.
class ShellTabTracker {
  String? tab;
}

@Riverpod(keepAlive: true)
ShellTabTracker shellTabTracker(Ref ref) => ShellTabTracker();

/// The saved point once it may be restored: unlocked, a company ready and
/// no auto-lock decision in flight (as for notification deep links). Null
/// otherwise.
@Riverpod(keepAlive: true)
ResumePoint? readyResumePoint(Ref ref) {
  final point = ref.watch(resumePointStoreProvider);
  if (point == null) return null;
  final stage = ref.watch(
    sessionControllerProvider.select((SessionState s) => s.stage),
  );
  if (stage != AuthStage.unlocked) return null;
  if (ref.watch(companyGateProvider) != CompanyGate.ready) return null;
  if (ref.watch(lockControllerProvider) != null) return null;
  if (ref.watch(lockCheckInFlightProvider) > 0) return null;
  return point;
}
