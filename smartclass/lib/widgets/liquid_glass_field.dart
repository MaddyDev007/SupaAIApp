import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'liquid_glass.dart';
import 'package:smartclass/screens/theme/theme_service.dart';

/// Text field with the LiquidGlass look. Lifts and glows when focused.
class LiquidGlassField extends StatefulWidget {
  const LiquidGlassField({
    super.key,
    this.controller,
    this.hint,
    this.icon,
    this.password = false,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.maxLines = 1,
  });

  final TextEditingController? controller;
  final String? hint;
  final IconData? icon;
  final bool password, autofocus;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onChanged, onSubmitted;
  final int maxLines;

  @override
  State<LiquidGlassField> createState() => _LiquidGlassFieldState();
}

class AppStyleSearchField extends StatelessWidget {
  const AppStyleSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppStyle>(
      valueListenable: ThemeService.appStyleNotifier,
      builder: (context, style, _) {
        if (style == AppStyle.liquidGlass) {
          return LiquidGlassField(
            controller: controller,
            hint: hint,
            icon: Icons.search,
            onChanged: onChanged,
          );
        }
        return TextField(
          controller: controller,
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: const Icon(Icons.search, color: Colors.grey),
            filled: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        );
      },
    );
  }
}

class AppStyleSearchLayout extends StatelessWidget {
  const AppStyleSearchLayout({
    super.key,
    required this.search,
    required this.content,
  });

  final Widget search;
  final Widget content;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppStyle>(
      valueListenable: ThemeService.appStyleNotifier,
      builder: (context, style, _) {
        if (style != AppStyle.liquidGlass) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: search,
              ),
              const SizedBox(height: 8),
              Expanded(child: content),
            ],
          );
        }
        return Stack(
          children: [
            Positioned.fill(child: content),
            Positioned(top: 12, left: 16, right: 16, child: search),
          ],
        );
      },
    );
  }
}

class _LiquidGlassFieldState extends State<LiquidGlassField> {
  bool _focused = false;
  late bool _hidden = widget.password;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = theme.primaryColor;
    final idle = Colors.transparent;
    const radius = 18.0;

    return AnimatedScale(
      scale: _focused ? 1.03 : 1.0,
      duration: const Duration(milliseconds: 500),
      curve: Curves.elasticOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, _focused ? -3.0 : 0.0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: _focused ? 0.24 : 0.10),
              blurRadius: _focused ? 18 : 10,
              spreadRadius: _focused ? 1 : 0,
              offset: Offset(0, _focused ? 8 : 4),
            ),
          ],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: _focused ? accent : idle.withValues(alpha: 0.0),
            width: _focused ? 1.8 : 1.0,
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: LiquidGlass(
                  radius: radius,
                  padding: EdgeInsets.zero,
                  tint: _focused
                      ? accent.withValues(alpha: 0.10)
                      : (dark ? Colors.white : const Color(0xFF405A78))
                            .withValues(alpha: 0.0),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onFocusChange: (value) {
                if (value) HapticFeedback.selectionClick();
                setState(() => _focused = value);
              },
              child: TextField(
                controller: widget.controller,
                autofocus: widget.autofocus,
                obscureText: _hidden,
                keyboardType: widget.keyboardType,
                textCapitalization: widget.textCapitalization,
                maxLines: widget.password ? 1 : widget.maxLines,
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
                cursorColor: accent,
                decoration: InputDecoration(
                  hintText: widget.hint,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 16,
                  ),
                  prefixIcon: widget.icon == null
                      ? null
                      : Icon(
                          widget.icon,
                          color: _focused
                              ? accent
                              : theme.iconTheme.color?.withValues(
                                      alpha: 0.72,
                                    ) ??
                                    accent.withValues(alpha: 0.72),
                        ),
                  suffixIcon: !widget.password
                      ? null
                      : IconButton(
                          tooltip: _hidden ? 'Show password' : 'Hide password',
                          icon: Icon(
                            _hidden
                                ? Icons.visibility_rounded
                                : Icons.visibility_off_rounded,
                            color: idle,
                          ),
                          onPressed: () => setState(() => _hidden = !_hidden),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
