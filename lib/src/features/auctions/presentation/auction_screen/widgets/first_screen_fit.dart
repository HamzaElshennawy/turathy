import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lays its children out top to bottom at full width, like a [Column].
///
/// Every child but the last keeps its natural height. The last child (the
/// lot's main image) may be only as tall as what is left of [maxHeight], and
/// never shorter than [minLastHeight]. With [maxHeight] set to the visible
/// height of the live screen's scroll area, the title and the whole image are
/// on the first screen, above the fixed bidding panel, whatever the title's
/// length. A last child that is already short enough keeps its own height.
///
/// Children wrapped in [FirstScreenFitMovable] may move below the last child.
/// When leaving them in place would give the last child less than
/// [preferredLastHeight], they move from the top, one at a time, until the
/// image keeps that height. A moved child is reached by scrolling.
class FirstScreenFit extends MultiChildRenderObjectWidget {
  const FirstScreenFit({
    super.key,
    required this.maxHeight,
    this.minLastHeight = 48,
    this.preferredLastHeight = 0,
    super.children,
  });

  final double maxHeight;
  final double minLastHeight;
  final double preferredLastHeight;

  /// Height left for the last child after [usedAbove] of [maxHeight].
  static double roomForLast({
    required double maxHeight,
    required double usedAbove,
    required double minLastHeight,
  }) {
    if (!maxHeight.isFinite) return double.infinity;
    return math.max(minLastHeight, maxHeight - usedAbove);
  }

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderFirstScreenFit(
      maxHeight: maxHeight,
      minLastHeight: minLastHeight,
      preferredLastHeight: preferredLastHeight,
    );
  }

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFirstScreenFit)
      ..maxHeight = maxHeight
      ..minLastHeight = minLastHeight
      ..preferredLastHeight = preferredLastHeight;
  }
}

/// Marks a child of a [FirstScreenFit] that may move below its last child.
class FirstScreenFitMovable extends ParentDataWidget<FirstScreenFitParentData> {
  const FirstScreenFitMovable({super.key, required super.child});

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData;
    if (data is FirstScreenFitParentData && !data.movable) {
      data.movable = true;
      renderObject.parent?.markNeedsLayout();
    }
  }

  @override
  Type get debugTypicalAncestorWidgetClass => FirstScreenFit;
}

/// Parent data of a [FirstScreenFit] child.
class FirstScreenFitParentData extends ContainerBoxParentData<RenderBox> {
  /// Set by [FirstScreenFitMovable].
  bool movable = false;
}

class _RenderFirstScreenFit extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, FirstScreenFitParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, FirstScreenFitParentData> {
  _RenderFirstScreenFit({
    required double maxHeight,
    required double minLastHeight,
    required double preferredLastHeight,
  }) : _maxHeight = maxHeight,
       _minLastHeight = minLastHeight,
       _preferredLastHeight = preferredLastHeight;

  double _maxHeight;
  set maxHeight(double value) {
    if (value == _maxHeight) return;
    _maxHeight = value;
    markNeedsLayout();
  }

  double _minLastHeight;
  set minLastHeight(double value) {
    if (value == _minLastHeight) return;
    _minLastHeight = value;
    markNeedsLayout();
  }

  double _preferredLastHeight;
  set preferredLastHeight(double value) {
    if (value == _preferredLastHeight) return;
    _preferredLastHeight = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! FirstScreenFitParentData) {
      child.parentData = FirstScreenFitParentData();
    }
  }

  FirstScreenFitParentData _data(RenderBox child) =>
      child.parentData! as FirstScreenFitParentData;

  BoxConstraints _lastConstraints(double width, double usedAbove) {
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: FirstScreenFit.roomForLast(
        maxHeight: _maxHeight,
        usedAbove: usedAbove,
        minLastHeight: _minLastHeight,
      ),
    );
  }

  /// Movable children that leave the top, in order, until the last child can
  /// keep the height it prefers. Live layout still has one movable child, the
  /// lot strip. Prep adds the banner and the pre-auction indicator.
  List<RenderBox> _childrenToMove(
    double width,
    List<(RenderBox child, double height)> above,
  ) {
    final last = lastChild;
    if (last == null || !_maxHeight.isFinite) return const [];
    final wanted = math.min(
      _preferredLastHeight,
      last.getMaxIntrinsicHeight(width),
    );
    var used = 0.0;
    for (final item in above) {
      used += item.$2;
    }
    final moved = <RenderBox>[];
    for (final item in above) {
      if (_maxHeight - used >= wanted) break;
      if (!_data(item.$1).movable || item.$2 <= 0) continue;
      moved.add(item.$1);
      used -= item.$2;
    }
    return moved;
  }

  double _heightKeptAbove(
    List<(RenderBox child, double height)> above,
    List<RenderBox> moved,
  ) {
    var kept = 0.0;
    for (final item in above) {
      if (!moved.contains(item.$1)) kept += item.$2;
    }
    return kept;
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final width = constraints.maxWidth;
    final itemConstraints = BoxConstraints.tightFor(width: width);
    final above = <(RenderBox, double)>[];
    var usedAbove = 0.0;
    var child = firstChild;
    while (child != null && child != lastChild) {
      final height = child.getDryLayout(itemConstraints).height;
      above.add((child, height));
      usedAbove += height;
      child = childAfter(child);
    }
    final moved = _childrenToMove(width, above);
    final last = lastChild;
    final lastHeight = last == null
        ? 0.0
        : last
              .getDryLayout(
                _lastConstraints(width, _heightKeptAbove(above, moved)),
              )
              .height;
    return constraints.constrain(Size(width, usedAbove + lastHeight));
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final itemConstraints = BoxConstraints.tightFor(width: width);
    final last = lastChild;

    // Every child but the last, at its natural height.
    final above = <(RenderBox, double)>[];
    var child = firstChild;
    while (child != null && child != last) {
      child.layout(itemConstraints, parentUsesSize: true);
      above.add((child, child.size.height));
      child = childAfter(child);
    }
    final moved = _childrenToMove(width, above);
    final keptAbove = _heightKeptAbove(above, moved);

    // The last child gets the room that is left above the fold.
    last?.layout(_lastConstraints(width, keptAbove), parentUsesSize: true);

    var y = 0.0;
    child = firstChild;
    while (child != null) {
      if (!moved.contains(child)) {
        _data(child).offset = Offset(0, y);
        y += child.size.height;
      }
      child = childAfter(child);
    }
    for (final item in moved) {
      _data(item).offset = Offset(0, y);
      y += item.size.height;
    }
    size = constraints.constrain(Size(width, y));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}
