import 'package:flutter/material.dart';

import '../../domain/ledger/validators.dart' show ValidationError;
import 'form_reveal.dart';

export '../../domain/ledger/validators.dart' show ValidationError;

/// One field error of a form: [ValidationError.field] is the form's own id
/// for the field, [ValidationError.message] the user-facing text.
typedef FieldError = ValidationError;

/// The save gate of one form: **one** error list feeds both what is shown
/// and what blocks Save ("error visible ⇔ save blocked"), and the inputs
/// the validators depend on are frozen while the save is in flight.
///
/// Usage (inside a `State`):
///
/// ```dart
/// final _gate = FormGate();
///
/// Widget build(BuildContext context) {
///   final view = _gate.frozenOr(ref.watch(liveProvider));
///   final errors = _errors(view);                   // the single source
///   TextField(decoration: InputDecoration(
///     errorText: _gate.errorFor(errors, 'amount')));  // shown
///   FilledButton(onPressed: _gate.saving ? null : () => _save(view, errors));
/// }
///
/// Future<void> _save(View view, List<FieldError> errors) async {
///   final ok = _gate.trySubmit(errors, freeze: view, revealIn: context);
///   setState(() {});
///   if (!ok) return;                                 // blocked
///   try { await write(); _gate.succeeded(); }        // closes / navigates
///   catch (_) { setState(_gate.failed); }            // keeps the form
/// }
/// ```
///
/// Why the freeze: a ledger write lands in the local Firestore cache at
/// once and the repository then waits up to 2 s for the server ack. A form
/// that kept validating its typed values against the **live** data would
/// see its own write (outstanding already reduced, the new borrower's
/// number already taken) and paint a red error on a save that succeeded.
///
/// The gate is a plain object: the owning `State` calls `setState` after
/// [trySubmit], [touch], [failed] and [reset].
class FormGate {
  /// A gate whose errors show once the field is touched or Save is pressed.
  FormGate() : immediate = false;

  /// A gate whose errors show as soon as they apply (forms that already
  /// validate live, with a Save that is disabled while any error exists).
  FormGate.immediate() : immediate = true;

  /// Every error shows at once, before any touch or Save.
  final bool immediate;

  bool _submitted = false;
  bool _saving = false;
  bool _frozen = false;
  Object? _snapshot;
  final Set<String> _touched = <String>{};
  final Map<String, GlobalKey> _anchors = <String, GlobalKey>{};

  /// Save was pressed at least once: every error is shown from now on.
  bool get submitted => _submitted;

  /// A save passed the gate and has not finished yet.
  bool get saving => _saving;

  /// The validation context is frozen (from a passed [trySubmit] until
  /// [failed] or [reset]; kept after [succeeded] while the form leaves).
  bool get frozen => _frozen;

  /// [live] while editing; the snapshot taken by [trySubmit] while frozen.
  /// Build the errors from this, never from the live value directly.
  T frozenOr<T>(T live) {
    final s = _snapshot;
    return _frozen && s is T ? s : live;
  }

  /// Marks [field] as edited: its error shows before the first Save.
  void touch(String field) => _touched.add(field);

  /// Whether [field] was edited.
  bool isTouched(String field) => _touched.contains(field);

  /// Whether [field]'s error may be shown ([immediate], edited, or Save was
  /// pressed).
  bool shows(String field) =>
      immediate || _submitted || _touched.contains(field);

  /// The message to paint under [field]: its first error in [errors], once
  /// the field shows errors (see [shows]); else null.
  String? errorFor(Iterable<FieldError> errors, String field) {
    if (!shows(field)) return null;
    for (final e in errors) {
      if (e.field == field) return e.message;
    }
    return null;
  }

  /// A key for a custom field (one that is not an `InputDecorator`, e.g. a
  /// borrower picker card) so [trySubmit] can scroll to it. Wrap the field
  /// in a `KeyedSubtree(key: gate.anchor('borrower'), ...)`.
  GlobalKey anchor(String field) =>
      _anchors.putIfAbsent(field, () => GlobalKey(debugLabel: 'gate:$field'));

  /// Whether Save may write: nothing in flight and no error.
  bool canSave(Iterable<FieldError> errors) => !_saving && errors.isEmpty;

  /// Save was pressed. Marks the form submitted (every error now shows).
  ///
  /// - Blocked (returns false) when a save is already in flight, when
  ///   [form]'s validators fail, or when [errors] is not empty. The first
  ///   error on screen (under [revealIn]) is scrolled into view and its
  ///   input focused.
  /// - Passed (returns true): the gate is now [saving], and [freeze] (the
  ///   live inputs the validators read) is what [frozenOr] returns until
  ///   [failed] or [reset].
  bool trySubmit(
    Iterable<FieldError> errors, {
    Object? freeze,
    FormState? form,
    BuildContext? revealIn,
  }) {
    if (_saving) return false;
    _submitted = true;
    if (form != null && !validateAndRevealFirstError(form)) return false;
    if (errors.isNotEmpty) {
      if (revealIn != null) _revealAfterPaint(revealIn, errors);
      return false;
    }
    _saving = true;
    _frozen = true;
    _snapshot = freeze;
    return true;
  }

  /// The write failed: unfreeze and keep the form (with its typed values)
  /// so the failure can be shown and Save pressed again.
  void failed() {
    _saving = false;
    _frozen = false;
    _snapshot = null;
  }

  /// The write went through and the form is closing or navigating away:
  /// no longer saving, but the validation context stays frozen so nothing
  /// re-derives from the post-write data during the exit animation.
  void succeeded() => _saving = false;

  /// Back to a fresh form (for forms that stay open after a save).
  void reset() {
    failed();
    _submitted = false;
    _touched.clear();
  }

  /// After the frame that paints the errors, reveals the topmost one.
  void _revealAfterPaint(BuildContext scope, Iterable<FieldError> errors) {
    final fields = <String>{for (final e in errors) e.field};
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!scope.mounted) return;
        final target = firstVisibleError(
          scope,
          anchors: <BuildContext>[
            for (final f in fields)
              if (_anchors[f]?.currentContext case final BuildContext c) c,
          ],
        );
        if (target != null) revealField(target);
      })
      ..scheduleFrame();
  }
}

/// The topmost (then leftmost) laid-out error under [scope]: any
/// `InputDecorator` painting an `errorText`, or one of [anchors] (custom
/// fields that have an error). Null when nothing is laid out.
BuildContext? firstVisibleError(
  BuildContext scope, {
  Iterable<BuildContext> anchors = const <BuildContext>[],
}) {
  final candidates = <BuildContext>[...anchors];
  void visit(Element e) {
    final w = e.widget;
    if (w is InputDecorator && w.decoration.errorText != null) {
      candidates.add(e);
      return;
    }
    e.visitChildren(visit);
  }

  if (scope is Element) scope.visitChildren(visit);
  BuildContext? best;
  Offset? bestAt;
  for (final c in candidates) {
    final box = c.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) continue;
    final at = box.localToGlobal(Offset.zero);
    if (bestAt == null ||
        at.dy < bestAt.dy ||
        (at.dy == bestAt.dy && at.dx < bestAt.dx)) {
      best = c;
      bestAt = at;
    }
  }
  return best;
}
