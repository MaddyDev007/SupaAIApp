import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_shaders/flutter_shaders.dart';

/// A reusable iOS-inspired liquid glass surface.
///
/// Use this for controls that should visually match [LiquidGlassNavBar], such
/// as floating action buttons and floating action bars.
class LiquidGlassSurface extends StatelessWidget {
  final Widget child;
  final BorderRadiusGeometry borderRadius;
  final EdgeInsetsGeometry padding;
  final double blur;

  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(28)),
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    this.blur = 10,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = borderRadius.resolve(Directionality.of(context));
    final base = dark ? const Color(0xFF1C1C1E) : Colors.white;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: dark ? const Color(0x33FFFFFF) : const Color(0x1F000000),
          width: 0.8,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.compose(
            outer: const ColorFilter.matrix(_saturate),
            inner: ImageFilter.blur(
              sigmaX: blur,
              sigmaY: blur,
              tileMode: TileMode.mirror,
            ),
          ),
          child: CustomPaint(
            foregroundPainter: _RimPainter(dark ? 0.45 : 1),
            child: ColoredBox(
              color: base.withValues(alpha: dark ? 0.50 : 0.45),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class LiquidGlassNavItem {
  final IconData icon;
  final String label;

  const LiquidGlassNavItem({required this.icon, required this.label});
}

class LiquidGlassNavBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<LiquidGlassNavItem> items;
  final bool useSafeArea;

  const LiquidGlassNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
    this.useSafeArea = true,
  });

  @override
  State<LiquidGlassNavBar> createState() => _LiquidGlassNavBarState();
}

class _LiquidGlassNavBarState extends State<LiquidGlassNavBar>
    with SingleTickerProviderStateMixin {
  static const _height = 64.0;
  static const _inset = 4.0;
  static const _pad = 28.0;

  // ---- Play with these ----
  static const _grow = 0.025; // bar growth while touching
  static const _magnetPower = 1.0; // 0 = off, 2 = strong
  static const _blur = 10.0; // bar blur

  late final Ticker _ticker;
  Duration _last = Duration.zero;

  late double _pos = widget.currentIndex.toDouble();
  late double _tail = _pos;
  late double _target = _pos;
  double _vel = 0, _tailVel = 0;
  double _lift = 0, _liftVel = 0;
  double _wobble = 0, _wobbleVel = 0;

  Offset _touch = Offset.zero;
  int? _pointer;
  int _fingerIndex = 0;
  double _itemWidth = 1;

  bool get _dragging => _pointer != null;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void didUpdateWidget(covariant LiquidGlassNavBar old) {
    super.didUpdateWidget(old);
    if (old.currentIndex != widget.currentIndex && !_dragging) {
      _moveTo(widget.currentIndex.toDouble());
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _moveTo(double target) {
    _target = target;
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    var dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.032);
    _last = elapsed;
    while (dt > 0) {
      final h = math.min(dt, 0.004);
      dt -= h;
      _vel += ((_target - _pos) * 320 - _vel * 28) * h;
      _pos += _vel * h;
      _tailVel += ((_pos - _tail) * 210 - _tailVel * 20) * h;
      _tail += _tailVel * h;
      final up = _dragging || (_target - _pos).abs() > 0.2 ? 1 : 0;
      _liftVel += ((up - _lift) * 380 - _liftVel * 26) * h;
      _lift += _liftVel * h;
      _wobbleVel += (-_wobble * 520 - _wobbleVel * 11) * h;
      _wobble += _wobbleVel * h;
    }
    if (!_dragging &&
        (_target - _pos).abs() < 0.001 &&
        (_tail - _pos).abs() < 0.001 &&
        _vel.abs() < 0.01 &&
        _lift.abs() < 0.001 &&
        _liftVel.abs() < 0.01 &&
        _wobble.abs() < 0.001 &&
        _wobbleVel.abs() < 0.01) {
      _pos = _tail = _target;
      _vel = _tailVel = _lift = _liftVel = _wobble = _wobbleVel = 0;
      _ticker.stop();
    }
    setState(() {});
  }

  int _indexAt(double dx) =>
      (dx / _itemWidth).floor().clamp(0, widget.items.length - 1).toInt();

  void _follow(Offset p) {
    _touch = p;
    final index = _indexAt(p.dx);
    if (index != _fingerIndex) {
      _fingerIndex = index;
      HapticFeedback.selectionClick();
    }
    final last = widget.items.length - 1.0;
    _moveTo((p.dx / _itemWidth - 0.5).clamp(0.0, last).toDouble());
  }

  void _select(int index) {
    _moveTo(index.toDouble());
    widget.onTap(index);
  }

  Widget _lens(Rect pill, double strength, bool dark, Widget child) {
    return ShaderBuilder(
      assetKey: 'shaders/liquid_lens.frag',
      (context, shader, child) => AnimatedSampler(
        (image, size, canvas) {
          final values = [
            size.width,
            size.height,
            pill.center.dx,
            pill.center.dy,
            pill.width / 2,
            pill.height / 2,
            strength,
            dark ? 1.0 : 0.0,
          ];
          for (var i = 0; i < values.length; i++) {
            shader.setFloat(i, values[i]);
          }
          shader.setImageSampler(0, image);
          canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
        },
        child: child!,
      ),
      child: child,
    );
  }

  Widget _items(Color color, {bool semantics = false}) {
    return Row(
      children: List.generate(widget.items.length, (i) {
        final item = widget.items[i];
        final content = ExcludeSemantics(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(item.icon, size: 24, color: color),
              const SizedBox(height: 2),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
        return Expanded(
          child: semantics
              ? Semantics(
                  button: true,
                  selected: widget.currentIndex == i,
                  label: item.label,
                  onTap: () => _select(i),
                  child: content,
                )
              : content,
        );
      }),
    );
  }

  // The whole bar leans and stretches towards the finger.
  Widget _magnet({required Widget child}) {
    final lift = _lift.clamp(0.0, 1.0).toDouble();
    final half = math.max(_itemWidth * widget.items.length / 2, 1.0);
    final x = ((_touch.dx - half) / half).clamp(-1.0, 1.0).toDouble();
    final y = ((_touch.dy - 28) / 60).clamp(-1.0, 1.0).toDouble();

    return Transform.translate(
      offset: Offset(x * 7, y * 8) * (lift * _magnetPower),
      child: Transform.scale(
        scaleX: 1 + (_grow + x.abs() * 0.015 * _magnetPower) * lift,
        scaleY: 1 + (_grow + y.abs() * 0.040 * _magnetPower) * lift,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF1C1C1E);
    final accent = dark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF);
    final base = dark ? const Color(0xFF1C1C1E) : Colors.white;
    const radius = BorderRadius.all(Radius.circular(_height / 2));

    final navBar = Padding(
        padding: const EdgeInsets.fromLTRB(21, 0, 21, 12),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: _magnet(
              child: SizedBox(
                height: _height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: radius,
                          border: Border.all(
                            color: dark
                                ? const Color(0x33FFFFFF)
                                : const Color(0x1F000000),
                            width: 0.8,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x1F000000),
                              blurRadius: 16,
                              blurStyle: BlurStyle.outer,
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: radius,
                          child: BackdropFilter(
                            filter: ImageFilter.compose(
                              outer: const ColorFilter.matrix(_saturate),
                              inner: ImageFilter.blur(
                                sigmaX: _blur,
                                sigmaY: _blur,
                                tileMode: TileMode.mirror,
                              ),
                            ),
                            child: CustomPaint(
                              foregroundPainter: _RimPainter(dark ? 0.45 : 1),
                              child: ColoredBox(
                                color: base.withValues(
                                  alpha: dark ? 0.50 : 0.45,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(_inset),
                        child: LayoutBuilder(
                          builder: (context, box) {
                            _itemWidth = box.maxWidth / widget.items.length;

                            final lift = _lift.clamp(0.0, 1.2).toDouble();
                            final glass = lift.clamp(0.0, 1.0).toDouble();
                            final pull = _dragging
                                ? ((_touch.dy - box.maxHeight / 2) * 0.14)
                                    .clamp(-5.0, 5.0)
                                    .toDouble()
                                : 0.0;
                            final lag = (_tail - _pos)
                                    .clamp(-0.6, 0.6)
                                    .toDouble() *
                                _itemWidth;
                            final thin = lag.abs() / _itemWidth * 0.28;
                            final head = (_pos + 0.5) * _itemWidth;
                            final half =
                                (_itemWidth + 10 * lift) * (1 + _wobble) / 2;
                            final h = (box.maxHeight + 0.1 * lift) *
                                (1 - thin - _wobble);
                            final top =
                                (box.maxHeight - h) / 2 + pull * lift;
                            final pill = Rect.fromLTRB(
                              head + math.min(lag, 0.0) - half,
                              top,
                              head + math.max(lag, 0.0) + half,
                              top + h,
                            );
                            final rrect = RRect.fromRectAndRadius(
                              pill,
                              Radius.circular(h / 2),
                            );

                            return Listener(
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: (e) {
                                if (_dragging) return;
                                _pointer = e.pointer;
                                _fingerIndex = widget.currentIndex;
                                _wobbleVel += 2.6;
                                HapticFeedback.lightImpact();
                                _follow(e.localPosition);
                              },
                              onPointerMove: (e) {
                                if (e.pointer == _pointer) {
                                  _follow(e.localPosition);
                                }
                              },
                              onPointerUp: (e) {
                                if (e.pointer != _pointer) return;
                                _pointer = null;
                                _wobbleVel -= 2.2;
                                HapticFeedback.mediumImpact();
                                _select(_indexAt(e.localPosition.dx));
                              },
                              onPointerCancel: (e) {
                                if (e.pointer != _pointer) return;
                                _pointer = null;
                                _moveTo(widget.currentIndex.toDouble());
                              },
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Positioned.fromRect(
                                    rect: pill,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        borderRadius:
                                            BorderRadius.circular(100),
                                        color: ink.withValues(
                                          alpha: 0.09 * (1 - glass),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: -_pad,
                                    top: -_pad,
                                    right: -_pad,
                                    bottom: -_pad,
                                    child: _lens(
                                      pill.shift(const Offset(_pad, _pad)),
                                      0.35 + 0.65 * glass,
                                      dark,
                                      Padding(
                                        padding: const EdgeInsets.all(_pad),
                                        child: Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            Positioned.fill(
                                              child: ClipPath(
                                                clipper:
                                                    _OutsideClipper(rrect),
                                                child: _items(
                                                  ink,
                                                  semantics: true,
                                                ),
                                              ),
                                            ),
                                            Positioned.fill(
                                              child: ClipRRect(
                                                clipper: _PillClipper(rrect),
                                                child: Transform.scale(
                                                  scale: 1 + 0.004 * lift,
                                                  origin: pill.center -
                                                      box.biggest.center(
                                                        Offset.zero,
                                                      ),
                                                  child: _items(accent),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned.fromRect(
                                    rect: pill,
                                    child: IgnorePointer(
                                      child: CustomPaint(
                                        painter: _DropletPainter(
                                          glass,
                                          _touch - pill.topLeft,
                                          dark,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

    return widget.useSafeArea ? SafeArea(child: navBar) : navBar;
  }
}

const List<double> _saturate = [
  1.630, -0.572, -0.058, 0, 0,
  -0.170, 1.228, -0.058, 0, 0,
  -0.170, -0.572, 1.742, 0, 0,
  0, 0, 0, 1, 0,
];

class _RimPainter extends CustomPainter {
  static const rimDark = 0.14; // edge darkness: 0.0 to 0.35
  static const rimShine = 1.0; // edge shine: 0.0 to 1.0

  final double strength;

  const _RimPainter(this.strength);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );
    Color white(double a) =>
        Colors.white.withValues(alpha: a * rimShine * strength);

    canvas.save();
    canvas.clipRRect(shape);

    // Dark curved edge.
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..color = Colors.black.withValues(alpha: rimDark)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // Shine: bright at top-left and bottom-right.
    canvas.drawRRect(
      shape.deflate(1.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [white(1), white(0.1), white(0.1), white(0.9)],
          stops: const [0, 0.35, 0.65, 1],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.strength != strength;
}

class _DropletPainter extends CustomPainter {
  final double strength;
  final Offset touch;
  final bool dark;

  const _DropletPainter(this.strength, this.touch, this.dark);

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );
    Color white(double v) => Colors.white.withValues(alpha: v * strength);
    Color black(double v) => Colors.black.withValues(alpha: v * strength);

    canvas.save();
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(40))
      ..addRRect(shape));
    canvas.drawRRect(
      shape.shift(const Offset(0, 7)),
      Paint()
        ..color = black(dark ? 0.50 : 0.20)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    canvas.restore();

    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          radius: 0.95,
          colors: dark
              ? [white(0), white(0.03), white(0.14)]
              : [black(0), black(0.02), black(0.08)],
          stops: const [0, 0.6, 1],
        ).createShader(rect),
    );
    canvas.drawCircle(
      touch,
      34,
      Paint()
        ..shader = RadialGradient(
          colors: [white(dark ? 0.22 : 0.55), white(0)],
        ).createShader(Rect.fromCircle(center: touch, radius: 34)),
    );
    final cap = Rect.fromLTWH(
      size.width * 0.16,
      3,
      size.width * 0.68,
      size.height * 0.26,
    );
    canvas.drawOval(
      cap,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [white(dark ? 0.24 : 0.75), white(0)],
        ).createShader(cap),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DropletPainter old) =>
      old.strength != strength || old.touch != touch || old.dark != dark;
}

class _PillClipper extends CustomClipper<RRect> {
  final RRect pill;

  const _PillClipper(this.pill);

  @override
  RRect getClip(Size size) => pill;

  @override
  bool shouldReclip(_PillClipper old) => old.pill != pill;
}

class _OutsideClipper extends CustomClipper<Path> {
  final RRect pill;

  const _OutsideClipper(this.pill);

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect((Offset.zero & size).inflate(40))
    ..addRRect(pill);

  @override
  bool shouldReclip(_OutsideClipper old) => old.pill != pill;
}
