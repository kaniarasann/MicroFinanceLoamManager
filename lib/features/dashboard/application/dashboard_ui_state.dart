import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'dashboard_ui_state.g.dart';

/// Whether the owner's Today › Business overview section is open, kept for
/// the session (the Today body is rebuilt on every tab switch). Null until
/// the owner first toggles it: the section then follows its per-size
/// default (open on expanded, closed on compact and medium). UI state only.
@Riverpod(keepAlive: true)
class BusinessOverviewExpanded extends _$BusinessOverviewExpanded {
  @override
  bool? build() => null;

  /// Remembers the owner's choice.
  void set(bool expanded) => state = expanded;
}
