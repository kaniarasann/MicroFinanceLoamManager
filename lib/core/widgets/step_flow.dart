import 'package:flutter/material.dart';

import '../theme/app_breakpoints.dart';
import '../theme/app_theme.dart';
import 'form_gate.dart';
import 'form_reveal.dart';

/// Builds one page's body. [showErrors] is true once Save was pressed or
/// Next was tapped on this page while it had an error: pass it to the
/// fields' `showAllErrors`.
typedef StepPageBuilder =
    Widget Function(BuildContext context, bool showErrors);

/// One page of a [StepFlow].
@immutable
class StepFlowPage {
  const StepFlowPage({
    required this.id,
    required this.title,
    required this.builder,
    this.subtitle,
    this.fields = const <String>{},
    this.catchAll = false,
    this.visible = true,
    this.optional = false,
    this.isEmpty,
    this.footerLine,
  });

  /// Stable id ('kind', 'amount', …); the page body is keyed
  /// `'${flowKey}_page_$id'`.
  final String id;

  /// The page heading (`headlineLg`).
  final String title;
  final String? subtitle;
  final StepPageBuilder builder;

  /// The `FormGate` field ids shown on this page. An id ending in `.*`
  /// matches by prefix (`'pastPayments.*'` owns `'pastPayments.3'`).
  final Set<String> fields;

  /// Also owns every error whose field no page lists.
  final bool catchAll;

  /// False = skipped on this branch (not counted, never shown).
  final bool visible;

  /// The primary reads "Skip" while [isEmpty] returns true.
  final bool optional;
  final bool Function()? isEmpty;

  /// Shown above the footer buttons (e.g. the running outflow line).
  final Widget? footerLine;

  /// Whether this page shows [field].
  bool owns(String field) {
    for (final f in fields) {
      if (f == field) return true;
      if (f.endsWith('.*') && field.startsWith(f.substring(0, f.length - 1))) {
        return true;
      }
    }
    return false;
  }
}

/// A form split into small pages: "Step n of N" + a progress bar, one page
/// at a time, and a footer with Back and one primary (Next, Skip, or the
/// submit on the last page, which is the Review).
///
/// - The screen keeps all the state and the single error list ([errors],
///   the same list its Save is gated on). Each error belongs to the page
///   that [StepFlowPage.owns] its field.
/// - Next is always tappable: with an error on the page it reveals it and
///   stays; otherwise it moves to the next visible page.
/// - [StepFlowState.goTo] with `returnToReview` (the Review "Edit" links):
///   Next then walks to the next page that has an error, else back to the
///   Review.
/// - Back (footer, app bar and system back) goes to the previous page; on
///   the first page it leaves. Nothing moves while [FormGate.saving].
/// - On an expanded window with a [sidePane], the flow and the pane sit
///   side by side (7 / 5) and the [hideOnExpanded] pages are skipped.
class StepFlow extends StatefulWidget {
  const StepFlow({
    required this.flowKey,
    required this.pages,
    required this.errors,
    required this.gate,
    required this.submitLabel,
    required this.submitKey,
    required this.onSubmit,
    this.submitError,
    this.sidePane,
    this.hideOnExpanded = const <String>{},
    this.appBarTitle,
    this.maxWidth = AppSizes.formMaxWidth,
    super.key,
  });

  final String flowKey;

  /// The pages in order; the last visible one is the Review.
  final List<StepFlowPage> pages;
  final List<FieldError> errors;
  final FormGate gate;
  final String submitLabel;
  final Key submitKey;
  final VoidCallback onSubmit;

  /// The failed-save message, shown on the Review (key `step_flow_error`).
  final String? submitError;
  final WidgetBuilder? sidePane;
  final Set<String> hideOnExpanded;
  final String? appBarTitle;

  /// The content column's max width.
  final double maxWidth;

  @override
  State<StepFlow> createState() => StepFlowState();
}

/// The [StepFlow]'s state: [currentId] and [goTo] for Review "Edit" links.
class StepFlowState extends State<StepFlow> {
  String? _currentId;
  bool _returnToReview = false;
  final Set<String> _revealed = <String>{};
  final GlobalKey _body = GlobalKey(debugLabel: 'step_flow_body');

  bool get _paneShown =>
      widget.sidePane != null && WindowSize.of(context).isExpanded;

  List<StepFlowPage> get _visible => <StepFlowPage>[
    for (final p in widget.pages)
      if (p.visible && !(_paneShown && widget.hideOnExpanded.contains(p.id))) p,
  ];

  /// The shown page (the next visible one when the current id became
  /// hidden on this branch).
  StepFlowPage _current(List<StepFlowPage> visible) {
    final id = _currentId;
    if (id != null) {
      for (final p in visible) {
        if (p.id == id) return p;
      }
      final at = widget.pages.indexWhere((StepFlowPage p) => p.id == id);
      for (final p in widget.pages.skip(at + 1)) {
        if (visible.contains(p)) return p;
      }
      return visible.last;
    }
    return visible.first;
  }

  /// The id of the page on screen.
  String get currentId => _current(_visible).id;

  /// Shows page [id]. With [returnToReview], Next goes back to the Review
  /// (via any page that now has an error).
  void goTo(String id, {bool returnToReview = false}) {
    if (widget.gate.saving) return;
    setState(() {
      _currentId = id;
      _returnToReview = returnToReview;
    });
  }

  List<FieldError> _errorsOf(StepFlowPage page) => <FieldError>[
    for (final e in widget.errors)
      if (page.owns(e.field) ||
          (page.catchAll &&
              !widget.pages.any((StepFlowPage p) => p.owns(e.field))))
        e,
  ];

  /// Shows [page] with its errors revealed and scrolls to the first.
  void _reveal(StepFlowPage page, List<FieldError> errors) {
    for (final e in errors) {
      widget.gate.touch(e.field);
    }
    setState(() {
      _currentId = page.id;
      _revealed.add(page.id);
    });
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        final scope = _body.currentContext;
        if (!mounted || scope == null) return;
        final target = firstVisibleError(
          scope,
          anchors: <BuildContext>[
            for (final e in errors)
              if (widget.gate.anchor(e.field).currentContext
                  case final BuildContext c)
                c,
          ],
        );
        if (target != null) revealField(target);
      })
      ..scheduleFrame();
  }

  void _next() {
    if (widget.gate.saving) return;
    final visible = _visible;
    final page = _current(visible);
    final own = _errorsOf(page);
    if (own.isNotEmpty) {
      _reveal(page, own);
      return;
    }
    final at = visible.indexOf(page);
    if (_returnToReview) {
      for (final p in visible.sublist(at + 1, visible.length - 1)) {
        final e = _errorsOf(p);
        if (e.isNotEmpty) {
          _reveal(p, e);
          return;
        }
      }
      setState(() {
        _returnToReview = false;
        _currentId = visible.last.id;
      });
      return;
    }
    setState(() => _currentId = visible[at + 1].id);
  }

  void _submit() {
    if (widget.gate.saving) return;
    final visible = _visible;
    for (final p in visible.sublist(0, visible.length - 1)) {
      final e = _errorsOf(p);
      if (e.isNotEmpty) {
        _reveal(p, e);
        break;
      }
    }
    widget.onSubmit();
  }

  void _back() {
    if (widget.gate.saving) return;
    final visible = _visible;
    final at = visible.indexOf(_current(visible));
    if (at <= 0) return;
    setState(() {
      _returnToReview = false;
      _currentId = visible[at - 1].id;
    });
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final page = _current(visible);
    final at = visible.indexOf(page);
    final isLast = at == visible.length - 1;
    final saving = widget.gate.saving;
    final margin = WindowSize.of(context).margin;
    final showErrors = widget.gate.submitted || _revealed.contains(page.id);

    final flow = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        child: ListView(
          key: ValueKey<String>('${widget.flowKey}_page_${page.id}'),
          padding: EdgeInsets.fromLTRB(
            margin,
            AppSpacing.md,
            margin,
            AppSpacing.xl,
          ),
          children: <Widget>[
            Text(
              isLast ? 'Review' : 'Step ${at + 1} of ${visible.length}',
              key: const ValueKey<String>('step_flow_counter'),
              style: AppTextStyles.labelMdTabular.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Semantics(
              header: true,
              child: Text(page.title, style: AppTextStyles.headlineLg),
            ),
            if (page.subtitle != null) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              Text(
                page.subtitle!,
                style: AppTextStyles.bodyMd.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            page.builder(context, showErrors),
          ],
        ),
      ),
    );

    return PopScope(
      canPop: !saving && at == 0,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: widget.appBarTitle == null ? null : Text(widget.appBarTitle!),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(AppSizes.progressBarHeight),
            child: LinearProgressIndicator(
              key: const ValueKey<String>('step_flow_progress'),
              value: (at + 1) / visible.length,
              minHeight: AppSizes.progressBarHeight,
              backgroundColor: AppColors.track,
              color: AppColors.primary,
            ),
          ),
        ),
        body: SafeArea(
          key: _body,
          top: false,
          child: _paneShown
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(flex: 7, child: flow),
                    Expanded(flex: 5, child: widget.sidePane!(context)),
                  ],
                )
              : flow,
        ),
        bottomNavigationBar: _footer(page, at, isLast, saving),
      ),
    );
  }

  Widget _footer(StepFlowPage page, int at, bool isLast, bool saving) {
    final skip = !isLast && page.optional && (page.isEmpty?.call() ?? false);
    final Key key = isLast
        ? widget.submitKey
        : ValueKey<String>(skip ? 'step_flow_skip' : 'step_flow_next');
    final label = isLast ? widget.submitLabel : (skip ? 'Skip' : 'Next');
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: AppInsets.cardCompact,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (page.footerLine != null) ...<Widget>[
                page.footerLine!,
                const SizedBox(height: AppSpacing.sm),
              ],
              if (isLast && widget.submitError != null) ...<Widget>[
                Text(
                  widget.submitError!,
                  key: const ValueKey<String>('step_flow_error'),
                  style: AppTextStyles.bodyMd.copyWith(
                    color: AppColors.overdue,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Row(
                children: <Widget>[
                  if (at > 0) ...<Widget>[
                    Expanded(
                      child: OutlinedButton(
                        key: const ValueKey<String>('step_flow_back'),
                        onPressed: saving ? null : _back,
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Back'),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      key: key,
                      onPressed: saving ? null : (isLast ? _submit : _next),
                      child: saving && isLast
                          ? const SizedBox.square(
                              dimension: AppSizes.iconSm,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.onPrimary,
                              ),
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(label, maxLines: 1),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
