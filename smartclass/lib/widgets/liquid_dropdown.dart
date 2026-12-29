import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'liquid_glass.dart';

class LiquidDropdownItem<T> {
  const LiquidDropdownItem({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// iOS style dropdown. A glass bubble follows the finger like a magnet.
class LiquidDropdown<T> extends StatefulWidget {
  const LiquidDropdown({
    super.key,
    required this.items,
    required this.onChanged,
    this.value,
    this.hint = 'Select',
    this.width = 220,
    this.menuWidth,
    this.triggerColor,
    this.triggerIcon,
  });

  final List<LiquidDropdownItem<T>> items;
  final ValueChanged<T> onChanged;
  final T? value;
  final String hint;
  final double width;
  final double? menuWidth;
  final Color? triggerColor;
  final IconData? triggerIcon;

  @override
  State<LiquidDropdown<T>> createState() => _LiquidDropdownState<T>();
}

class _LiquidDropdownState<T> extends State<LiquidDropdown<T>>
    with TickerProviderStateMixin {
  static const _row = 48.0;
  static const _pad = 6.0;
  static const _maxRows = 6;

  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _scroll = ScrollController();

  late final AnimationController _open;
  late final Ticker _ticker;

  Duration _last = Duration.zero;
  bool _above = false;
  bool _rightAligned = false;
  double _menuHeight = 0;
  Offset? _finger; // inside the menu, null when not touching
  int _hover = 0;
  double _y = 0, _vy = 0; // bubble top, in list coordinates
  double _x = 0, _vx = 0; // sideways pull

  int get _selected {
    final i = widget.items.indexWhere((e) => e.value == widget.value);
    return i < 0 ? 0 : i;
  }

  double get _viewHeight => math.min(widget.items.length, _maxRows) * _row;

  @override
  void initState() {
    super.initState();
    _open = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _ticker = createTicker(_tick);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _open.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _show() {
    if (_portal.isShowing) {
      _close();
      return;
    }
    if (widget.items.isEmpty) return;
    final box = context.findRenderObject() as RenderBox;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    final right = box.localToGlobal(Offset(box.size.width, 0)).dx;
    final space = MediaQuery.sizeOf(context).height - bottom;
    final requiredHeight = _viewHeight + _pad * 2 + 40;
    if (space >= requiredHeight) {
      _above = false;
    } else if (top >= requiredHeight) {
      _above = true;
    } else {
      // Neither side has the ideal height; use whichever side has more room.
      _above = top > space;
    }
    final availableHeight = _above ? top : space;
    _menuHeight = math.min(
      _viewHeight,
      math.max(_row, availableHeight - _pad * 2 - 16),
    );
    _rightAligned = right > MediaQuery.sizeOf(context).width -
        (widget.menuWidth ?? widget.width);
    _hover = _selected;
    _y = _hover * _row;
    _vy = _x = _vx = 0;
    _portal.show();
    _open.forward(from: 0);
    _last = Duration.zero;
    if (!_ticker.isActive) _ticker.start();
  }

  Future<void> _close() async {
    _finger = null;
    _ticker.stop();
    await _open.reverse();
    if (mounted && _portal.isShowing) _portal.hide();
  }

  void _tick(Duration elapsed) {
    var dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.032);
    _last = elapsed;
    final finger = _finger;

    // Long lists scroll when the finger nears the top or bottom.
    if (finger != null && _scroll.hasClients) {
      final dir = finger.dy < 30 ? -1 : (finger.dy > _menuHeight - 30 ? 1 : 0);
      if (dir != 0) {
        _scroll.jumpTo((_scroll.offset + dir * 260 * dt)
            .clamp(0.0, _scroll.position.maxScrollExtent));
      }
    }

    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    var targetY = _hover * _row;
    var targetX = 0.0;
    if (finger != null) {
      targetY = (finger.dy + offset - _row / 2)
          .clamp(0.0, (widget.items.length - 1) * _row);
      targetX = ((finger.dx - (widget.menuWidth ?? widget.width) / 2) * 0.08)
          .clamp(-8.0, 8.0);
      final index = (targetY / _row).round();
      if (index != _hover) {
        _hover = index;
        HapticFeedback.selectionClick();
      }
    }

    while (dt > 0) {
      final h = math.min(dt, 0.004);
      dt -= h;
      _vy += ((targetY - _y) * 420 - _vy * 30) * h;
      _y += _vy * h;
      _vx += ((targetX - _x) * 300 - _vx * 20) * h;
      _x += _vx * h;
    }
    setState(() {});
  }

  void _pick() {
    final item = widget.items[_hover];
    _finger = null;
    HapticFeedback.mediumImpact();
    widget.onChanged(item.value);
    _close();
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.items.indexWhere((e) => e.value == widget.value);
    final label = index < 0 ? null : widget.items[index].label;
    final primary = widget.triggerColor ?? Theme.of(context).primaryColor;

    return TapRegion(
      groupId: this,
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _portal,
          overlayChildBuilder: _menu,
          child: SizedBox(
            width: widget.width,
            child: LiquidGlass(
              onTap: _show,
              radius: 18,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: widget.triggerIcon != null
                  ? Icon(widget.triggerIcon, size: 22, color: primary)
                  : Row(
                children: [
                  Expanded(
                    child: Text(
                      label ?? widget.hint,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.unfold_more_rounded,
                    size: 20,
                    color: primary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _menu(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF1C1C1E);
    final accent = theme.primaryColor;
    final from = _above ? Alignment.bottomCenter : Alignment.topCenter;
    final stretch = (_vy.abs() / 2600).clamp(0.0, 0.25);
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    final radius = BorderRadius.circular(26);
    final targetBelow = _rightAligned ? Alignment.bottomRight : Alignment.bottomLeft;
    final targetAbove = _rightAligned ? Alignment.topRight : Alignment.topLeft;
    final followerAnchor = _rightAligned
        ? (_above ? Alignment.bottomRight : Alignment.topRight)
        : (_above ? Alignment.bottomLeft : Alignment.topLeft);

    return Positioned(
      width: widget.menuWidth ?? widget.width,
      child: CompositedTransformFollower(
        link: _link,
        showWhenUnlinked: false,
        targetAnchor: _above ? targetAbove : targetBelow,
        followerAnchor: followerAnchor,
        offset: Offset(0, _above ? -8 : 8),
        child: TapRegion(
          groupId: this,
          onTapOutside: (_) => _close(),
          child: ScaleTransition(
            alignment: from,
            scale: Tween(begin: 0.6, end: 1.0).animate(
              CurvedAnimation(parent: _open, curve: Curves.easeOutBack),
            ),
            child: Stack(
                children: [
                  // Light frost so the options stay readable.
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: radius,
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                        // Paint a translucent surface in the same pass so the
                        // backdrop blur is present from the first transition
                        // frame through the last one.
                        child: ColoredBox(
                          color: Color(0x1AFFFFFF),
                          child: SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                  // Same glass as liquid_glass.dart, without press effect.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: LiquidGlass(
                        radius: 26,
                        padding: EdgeInsets.zero,
                        refract: false,
                        tint: (dark ? const Color(0xFF1C1C1E) : Colors.white)
                            .withValues(alpha: 0.40),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: Padding(
                      padding: const EdgeInsets.all(_pad),
                      child: SizedBox(
                          height: _menuHeight,
                          child: Listener(
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: (e) => _finger = e.localPosition,
                            onPointerMove: (e) => _finger = e.localPosition,
                            onPointerUp: (e) {
                              final y = e.localPosition.dy;
                              // Releasing outside the list cancels.
                              if (y < 0 || y > _menuHeight) {
                                _finger = null;
                                return;
                              }
                              _hover = ((y + offset) / _row)
                                  .floor()
                                  .clamp(0, widget.items.length - 1);
                              _pick();
                            },
                            onPointerCancel: (_) => _finger = null,
                            child: SingleChildScrollView(
                              controller: _scroll,
                              physics: const NeverScrollableScrollPhysics(),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Column(
                                    children: [
                                      for (var i = 0;
                                          i < widget.items.length;
                                          i++)
                                        _tile(i, ink, accent),
                                    ],
                                  ),
                                  // The liquid bubble, above the text.
                                  Positioned(
                                    left: _x - 4 * stretch,
                                    right: -_x - 4 * stretch,
                                    top: _y - _row * stretch / 2,
                                    height: _row * (1 + stretch),
                                    child: const IgnorePointer(
                                      child: LiquidGlass(
                                        padding: EdgeInsets.zero,
                                        refract: false,
                                        child: SizedBox.expand(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ),
          ),
        ),
      );
    }

  Widget _tile(int i, Color ink, Color accent) {
    final item = widget.items[i];
    // 1 when the bubble is right on this row.
    final near = (1 - (_y - i * _row).abs() / _row).clamp(0.0, 1.0);
    final color = item.value == widget.value ? accent : ink;

    return Semantics(
      button: true,
      selected: item.value == widget.value,
      onTap: () {
        _hover = i;
        _pick();
      },
      child: SizedBox(
        height: _row,
        child: Transform.scale(
          scale: 1 + 0.06 * near,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                if (item.icon != null) ...[
                  Icon(item.icon, size: 20, color: color),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    item.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: color, fontSize: 15),
                  ),
                ),
                if (item.value == widget.value)
                  Icon(Icons.check_rounded, size: 18, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
