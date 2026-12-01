import 'dart:async';

import 'package:flutter/widgets.dart';

/// How long the scroll to the first invalid field takes.
const Duration formRevealDuration = Duration(milliseconds: 250);

/// Validates [form] like `FormState.validate()`, and when something is
/// invalid scrolls the **topmost** invalid field into view and focuses it,
/// so an error below the fold (e.g. "Enter a mobile number" on a tablet)
/// is never invisible. Returns true when the form is valid.
bool validateAndRevealFirstError(FormState? form) {
  if (form == null) return false;
  final invalid = form.validateGranularly();
  if (invalid.isEmpty) return true;
  final first = firstOnScreen(invalid);
  if (first != null) revealField(first.context);
  return false;
}

/// The field nearest the top (then the left) of the screen; laid-out
/// fields only, else any.
FormFieldState<Object?>? firstOnScreen(
  Iterable<FormFieldState<Object?>> fields,
) {
  FormFieldState<Object?>? best;
  Offset? bestAt;
  for (final f in fields) {
    final box = f.context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) continue;
    final at = box.localToGlobal(Offset.zero);
    if (bestAt == null ||
        at.dy < bestAt.dy ||
        (at.dy == bestAt.dy && at.dx < bestAt.dx)) {
      best = f;
      bestAt = at;
    }
  }
  return best ?? (fields.isEmpty ? null : fields.first);
}

/// Focuses [field]'s first text input, if any, then (after the frame that
/// lays out the error text, and after any caret auto-scroll) scrolls the
/// field into view a little below the top.
void revealField(BuildContext field) {
  FocusNode? node;
  void visit(Element e) {
    if (node != null) return;
    final w = e.widget;
    if (w is EditableText) {
      node = w.focusNode;
      return;
    }
    e.visitChildElements(visit);
  }

  if (field is Element) field.visitChildElements(visit);
  node?.requestFocus();
  WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      if (!field.mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          field,
          alignment: 0.2,
          duration: formRevealDuration,
          curve: Curves.easeOut,
        ),
      );
    })
    ..scheduleFrame();
}
