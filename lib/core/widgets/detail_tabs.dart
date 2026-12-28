import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'segmented_toggle.dart';

/// One tab of [DetailTabs]: a label and a lazily called [builder].
class DetailTab {
  const DetailTab({required this.label, required this.builder});

  final String label;
  final WidgetBuilder builder;
}

/// Tab switcher driven by a [SegmentedToggle] (scrolls sideways when the
/// labels do not fit, e.g. at 1.3x text). A tab is built only when it is
/// first selected and is then kept alive, so each keeps its own state and
/// scroll position.
///
/// With a bounded height the tabs share it (an [IndexedStack]), and each
/// tab should scroll itself. With an unbounded height (inside a page
/// scroll view) only the selected tab takes space; the others stay
/// mounted offstage.
class DetailTabs extends StatefulWidget {
  const DetailTabs({
    required this.tabs,
    this.initialIndex = 0,
    this.onChanged,
    super.key,
  }) : assert(tabs.length > 0, 'At least one tab');

  final List<DetailTab> tabs;
  final int initialIndex;

  /// Called with the newly selected index.
  final ValueChanged<int>? onChanged;

  @override
  State<DetailTabs> createState() => _DetailTabsState();
}

class _DetailTabsState extends State<DetailTabs> {
  late int _index = widget.initialIndex.clamp(0, widget.tabs.length - 1);
  late final Set<int> _built = <int>{_index};

  void _select(int index) {
    if (index == _index) return;
    setState(() {
      _index = index;
      _built.add(index);
    });
    widget.onChanged?.call(index);
  }

  @override
  void didUpdateWidget(DetailTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.tabs.length) {
      _index = widget.tabs.length - 1;
      _built.add(_index);
    }
    _built.removeWhere((int i) => i >= widget.tabs.length);
  }

  Widget _tab(int i) => _built.contains(i)
      ? KeyedSubtree(
          key: ValueKey<int>(i),
          child: Builder(builder: widget.tabs[i].builder),
        )
      : const SizedBox.shrink();

  @override
  Widget build(BuildContext context) {
    final toggle = SegmentedToggle<int>(
      segments: <ToggleSegment<int>>[
        for (var i = 0; i < widget.tabs.length; i++)
          ToggleSegment<int>(value: i, label: widget.tabs[i].label),
      ],
      selected: _index,
      onChanged: _select,
      expand: true,
      scrollable: true,
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bounded = constraints.hasBoundedHeight;
        final count = widget.tabs.length;
        final body = bounded
            ? IndexedStack(
                index: _index,
                sizing: StackFit.expand,
                children: <Widget>[for (var i = 0; i < count; i++) _tab(i)],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < count; i++)
                    Visibility(
                      visible: i == _index,
                      maintainState: true,
                      child: _tab(i),
                    ),
                ],
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
          children: <Widget>[
            toggle,
            const SizedBox(height: AppSpacing.md),
            if (bounded) Expanded(child: body) else body,
          ],
        );
      },
    );
  }
}
