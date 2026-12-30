import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:smartclass/screens/theme/theme_service.dart';

/// Clear glass with a glossy edge and liquid touch feedback.
class LiquidGlass extends StatefulWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.onTap,
    this.radius = 999, // 999 = pill or circle
    this.padding = const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
    this.tint, // optional colour inside the glass
    this.refract = true, // turn off in long lists for speed
    this.interactive = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final bool refract;
  final bool interactive;

  @override
  State<LiquidGlass> createState() => _LiquidGlassState();
}

/// Dialog shell that follows the selected app interface style.
class AppStyleDialog extends StatelessWidget {
  const AppStyleDialog({super.key, required this.builder});

  final Widget Function(BuildContext context, bool liquidGlass) builder;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppStyle>(
      valueListenable: ThemeService.appStyleNotifier,
      builder: (context, style, _) {
        final liquid = style == AppStyle.liquidGlass;
        final content = builder(context, liquid);
        if (!liquid) return content;

        final theme = Theme.of(context);
        final dark = theme.brightness == Brightness.dark;
        final field = OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        );

        return Stack(
          children: [
            // Soft blur on the page behind.
            Positioned.fill(
              child: IgnorePointer(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            Theme(
              data: theme.copyWith(
                dialogTheme: DialogThemeData(
                  backgroundColor: theme.cardColor.withValues(alpha: 0.72),
                  surfaceTintColor: Colors.transparent,
                  shadowColor: Colors.black38,
                  elevation: 8,
                  shape: _GlassTileShape(dark),
                ),
                inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                  filled: true,
                  fillColor: (dark ? Colors.white : Colors.black).withValues(
                    alpha: 0.07,
                  ),
                  border: field,
                  enabledBorder: field,
                  focusedBorder: field,
                ),
              ),
              child: content,
            ),
          ],
        );
      },
    );
  }
}

// The glossy edge of LiquidGlassTile, drawn as the dialog's shape.
class _GlassTileShape extends ShapeBorder {
  const _GlassTileShape(this.dark);

  final bool dark;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => this;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()
        ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(28)));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final path = getOuterPath(rect);
    final k = dark ? 0.45 : 1.0;
    Color white(double a) => Colors.white.withValues(alpha: a * k);

    canvas.save();
    canvas.clipPath(path);

    // Soft glow just inside the edge.
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..color = white(0.30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // Bright bottom and top lips.
    for (final (shift, alpha) in const [(-2.4, 0.95), (1.4, 0.70)]) {
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          path,
          path.shift(Offset(0, shift)),
        ),
        Paint()..color = white(alpha),
      );
    }
    canvas.restore();

    // Thin outline so the edge shows on a pale page.
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = dark ? white(0.45) : const Color(0x26000000),
    );
  }
}

class _LiquidGlassState extends State<LiquidGlass>
    with SingleTickerProviderStateMixin {
  static Future<FragmentProgram>? _program;

  // 0 = resting, 1 = pressed. The spring overshoots, like jelly.
  late final AnimationController _press = AnimationController.unbounded(
    vsync: this,
  );

  FragmentShader? _shader;
  Offset _start = Offset.zero;
  Offset _touch = Offset.zero;

  @override
  void initState() {
    super.initState();
    if (widget.refract) _load();
  }

  Future<void> _load() async {
    try {
      final program = await (_program ??= FragmentProgram.fromAsset(
        'shaders/liquid_glass.frag',
      ));
      if (mounted) setState(() => _shader = program.fragmentShader());
    } catch (e) {
      debugPrint('LiquidGlass: shader failed: $e');
    }
  }

  @override
  void dispose() {
    _press.dispose();
    _shader?.dispose();
    super.dispose();
  }

  void _spring(double target) {
    _press.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 380, damping: 15),
        _press.value,
        target,
        _press.velocity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shader = _shader;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    final glass = Listener(
      onPointerDown: widget.interactive
          ? (e) {
              _start = _touch = e.localPosition;
              _spring(1);
            }
          : null,
      onPointerMove: widget.interactive
          ? (e) => _touch = e.localPosition
          : null,
      onPointerUp: widget.interactive ? (_) => _spring(0) : null,
      onPointerCancel: widget.interactive ? (_) => _spring(0) : null,
      child: AnimatedBuilder(
        animation: _press,
        builder: (context, child) {
          final v = _press.value;
          final drag = _touch - _start;
          // Stretch and lean towards the finger.
          final dx = (drag.dx / 60).clamp(-1.0, 1.0);
          final dy = (drag.dy / 60).clamp(-1.0, 1.0);
          return Transform.translate(
            offset: Offset(dx * 6, dy * 6) * v,
            child: Transform.scale(
              scaleX: 1 + (0.05 + dx.abs() * 0.05) * v,
              scaleY: 1 + (0.05 + dy.abs() * 0.07) * v,
              child: CustomPaint(
                painter: _ShadowPainter(widget.radius, dark),
                foregroundPainter: _GlossPainter(
                  widget.radius,
                  dark,
                  _touch,
                  v.clamp(0.0, 1.0),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(widget.radius),
                        child: ColoredBox(
                          color: Colors.transparent,
                          child:
                              widget.refract &&
                                  shader != null &&
                                  ImageFilter.isShaderFilterSupported
                              ? _Lens(shader, dpr, widget.radius)
                              : const SizedBox.expand(),
                        ),
                      ),
                    ),
                    if (widget.tint != null)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: widget.tint,
                            borderRadius: BorderRadius.circular(widget.radius),
                          ),
                        ),
                      ),
                    child!,
                  ],
                ),
              ),
            ),
          );
        },
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    );

    if (widget.onTap == null) return glass;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap!();
        },
        child: glass,
      ),
    );
  }
}

/// Text button with an optional icon. Also works as a floating button.
class LiquidGlassButton extends StatelessWidget {
  const LiquidGlassButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return LiquidGlass(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: color),
            const SizedBox(width: 9),
          ],
          Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class AppStyleActionButton extends StatelessWidget {
  const AppStyleActionButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.style,
  });

  final VoidCallback? onPressed;
  final Widget icon;
  final Widget label;
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppStyle>(
      valueListenable: ThemeService.appStyleNotifier,
      builder: (context, appStyle, _) {
        if (appStyle != AppStyle.liquidGlass) {
          return ElevatedButton.icon(
            onPressed: onPressed,
            icon: icon,
            label: label,
            style: style,
          );
        }

        final labelText = label is Text ? (label as Text).data ?? '' : '';
        final completed =
            labelText.contains('Uploaded') || labelText.contains('Generated');
        final primary = Theme.of(context).primaryColor;
        final contentColor = completed ? Colors.green : primary;

        return LiquidGlass(
          radius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          refract: false,
          // No solid blue fill: keep the surface transparent and let the
          // liquid rim/gloss provide the button treatment.
          tint: null,
          onTap: onPressed,
          child: ColorFiltered(
            colorFilter: ColorFilter.mode(contentColor, BlendMode.srcIn),
            child: SizedBox(
              width: double.infinity,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [icon, const SizedBox(width: 8), label],
              ),
            ),
          ),
        );
      },
    );
  }
}

class AppStylePanel extends StatelessWidget {
  const AppStylePanel({
    super.key,
    required this.child,
    required this.normalColor,
    this.radius = 16,
  });

  final Widget child;
  final Color normalColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppStyle>(
      valueListenable: ThemeService.appStyleNotifier,
      builder: (context, style, _) {
        if (style == AppStyle.liquidGlass) {
          return LiquidGlass(
            radius: radius,
            padding: EdgeInsets.zero,
            refract: false,
            interactive: false,
            child: child,
          );
        }
        return Card(
          elevation: 6,
          color: normalColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          child: child,
        );
      },
    );
  }
}

/// Round glass icon button.
class LiquidGlassIconButton extends StatelessWidget {
  const LiquidGlassIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.label, // read by screen readers
    this.size = 52,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: SizedBox.square(
        dimension: size,
        child: LiquidGlass(
          onTap: onTap,
          padding: EdgeInsets.zero,
          child: SizedBox.square(
            dimension: size,
            child: Icon(icon, size: size * 0.46),
          ),
        ),
      ),
    );
  }
}

class AppStyleIconAction extends StatelessWidget {
  const AppStyleIconAction({
    super.key,
    required this.icon,
    required this.onTap,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppStyle>(
      valueListenable: ThemeService.appStyleNotifier,
      builder: (context, style, _) {
        if (style == AppStyle.liquidGlass) {
          return LiquidGlass(
            radius: 13,
            padding: EdgeInsets.zero,
            refract: false,
            tint: color.withValues(alpha: 0.12),
            onTap: onTap,
            child: SizedBox.square(
              dimension: 42,
              child: Icon(icon, size: 21, color: color),
            ),
          );
        }
        return InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(50),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(icon, color: color),
          ),
        );
      },
    );
  }
}

/// A glass bar holding several actions.
class LiquidGlassActionBar extends StatelessWidget {
  const LiquidGlassActionBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LiquidGlass(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

/// Glass list tile.
class LiquidGlassTile extends StatelessWidget {
  const LiquidGlassTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
  });

  final Widget title;
  final Widget? subtitle, leading, trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return LiquidGlass(
      onTap: onTap,
      radius: 22,
      padding: EdgeInsets.zero,
      refract: false,
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          title: title,
          subtitle: subtitle,
          leading: leading,
          trailing: trailing,
        ),
      ),
    );
  }
}

RRect _shape(Size size, double radius) => RRect.fromRectAndRadius(
  Offset.zero & size,
  Radius.circular(radius.clamp(0.0, size.shortestSide / 2)),
);

class _ShadowPainter extends CustomPainter {
  const _ShadowPainter(this.radius, this.dark);

  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = _shape(size, radius);
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect((Offset.zero & size).inflate(40))
        ..addRRect(shape),
    );
    canvas.drawRRect(
      shape.shift(const Offset(3, 7)),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.0 : 0.0)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShadowPainter old) =>
      old.radius != radius || old.dark != dark;
}

class _GlossPainter extends CustomPainter {
  const _GlossPainter(this.radius, this.dark, this.touch, this.press);

  final double radius, press;
  final bool dark;
  final Offset touch;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = _shape(size, radius);
    final path = Path()..addRRect(shape);
    final k = dark ? 0.45 : 1.0;
    Color white(double a) => Colors.white.withValues(alpha: a * k);
    Color edge(double a) =>
        dark ? white(a) : Colors.black.withValues(alpha: a * 0.15);

    canvas.save();
    canvas.clipRRect(shape);

    // Faint body and soft glow just inside the edge.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [white(0.16), white(0.03), white(0.10)],
        ).createShader(rect),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..color = edge(0.30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // Bright crescents on the bottom and top lips.
    for (final (shift, alpha) in const [(-2.4, 0.95), (1.4, 0.80)]) {
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          path,
          path.shift(Offset(0, shift)),
        ),
        Paint()
          ..color = white(alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.5),
      );
    }

    // Light spreading from the finger.
    if (press > 0) {
      final r = size.shortestSide * 1.2;
      canvas.drawCircle(
        touch,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [white(0.60 * press), white(0)],
          ).createShader(Rect.fromCircle(center: touch, radius: r)),
      );
    }
    canvas.restore();

    // Thin rim, brightest at top-left and bottom-right.
    canvas.drawRRect(
      shape.deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [edge(1), edge(0.35), edge(0.35), edge(1)],
          stops: const [0, 0.3, 0.7, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlossPainter old) =>
      old.radius != radius ||
      old.dark != dark ||
      old.touch != touch ||
      old.press != press;
}

/// Bends the page behind the glass edge. No blur.
class _Lens extends LeafRenderObjectWidget {
  const _Lens(this.shader, this.dpr, this.radius);

  final FragmentShader shader;
  final double dpr, radius;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLens(this);

  @override
  void updateRenderObject(BuildContext context, _RenderLens r) {
    r.config = this;
    r.markNeedsPaint();
  }
}

class _RenderLens extends RenderBox {
  _RenderLens(this.config);

  _Lens config;
  Rect? _painted;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool get alwaysNeedsCompositing => true;

  Rect get _onScreen =>
      MatrixUtils.transformRect(getTransformTo(null), Offset.zero & size);

  @override
  void paint(PaintingContext context, Offset offset) {
    final rect = _painted = _onScreen;
    final d = config.dpr;
    final values = [
      rect.center.dx * d,
      rect.center.dy * d,
      rect.width / 2 * d,
      rect.height / 2 * d,
      config.radius.clamp(0.0, size.shortestSide / 2) * d,
      d,
    ];
    for (var i = 0; i < values.length; i++) {
      config.shader.setFloat(i + 2, values[i]);
    }
    final glass = (layer as BackdropFilterLayer?) ?? BackdropFilterLayer();
    glass.filter = ImageFilter.shader(config.shader);
    context.pushLayer(glass, (_, __) {}, offset);
    layer = glass;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached && _onScreen != _painted) markNeedsPaint();
    });
  }
}
