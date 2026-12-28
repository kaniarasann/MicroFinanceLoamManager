import 'package:flutter/foundation.dart';

import 'app_router.dart';

/// Where the user was when the app auto-locked, so the unlock can return
/// there instead of Today.
///
/// [base] is the router's base location (for `/home`, with the current tab
/// as `?tab=`); [pushed] are the locations pushed on top of it, bottom
/// first. Only company screens are kept, for the company that was active.
@immutable
class ResumePoint {
  const ResumePoint({
    required this.companyId,
    required this.base,
    this.pushed = const <String>[],
  });

  final String companyId;
  final String base;
  final List<String> pushed;

  @override
  bool operator ==(Object other) =>
      other is ResumePoint &&
      other.companyId == companyId &&
      other.base == base &&
      listEquals(other.pushed, pushed);

  @override
  int get hashCode => Object.hash(companyId, base, Object.hashAll(pushed));

  @override
  String toString() => 'ResumePoint($companyId, $base, $pushed)';
}

/// What to keep when the app locks, or null when there is nothing to
/// return to: no active company, or a base outside the company screens
/// (sign-in, onboarding, legal pages). A pushed location outside them ends
/// the stack there.
///
/// [homeTab] is the shell's current `?tab=` name: the shell does not write
/// its tab to the URL, so without it the unlock would land on Today.
ResumePoint? resumePointFor({
  required String? companyId,
  required Uri base,
  List<Uri> pushed = const <Uri>[],
  String? homeTab,
}) {
  if (companyId == null || companyId.isEmpty) return null;
  if (!AppRoutes.inCompanyShell(base.path)) return null;
  var baseUri = base;
  if (base.path == AppRoutes.home && homeTab != null) {
    baseUri = base.replace(
      queryParameters: <String, String>{
        ...base.queryParameters,
        AppRoutes.tabParam: homeTab,
      },
    );
  }
  final kept = <String>[];
  for (final p in pushed) {
    if (!AppRoutes.inCompanyShell(p.path)) break;
    kept.add(p.toString());
  }
  return ResumePoint(
    companyId: companyId,
    base: baseUri.toString(),
    pushed: List<String>.unmodifiable(kept),
  );
}

/// The saved [point] when it may be restored in [activeCompanyId], else
/// null (nothing saved, or another company is active now).
ResumePoint? resumableIn(ResumePoint? point, String? activeCompanyId) =>
    point != null && point.companyId == activeCompanyId ? point : null;
