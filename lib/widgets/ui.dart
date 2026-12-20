import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_settings.dart';

/// Brand colors + shared design system (cards, buttons, animations).
class AppColors {
  // Palette taken from the university logo: deep navy + amber.
  static const primary = Color(0xFF2A4494);
  static const navyDark = Color(0xFF0F1B4D);
  static const accent = Color(0xFFE08A00);
  static const green = Color(0xFF16A34A);
  static const red = Color(0xFFDC2626);
  static const orange = Color(0xFFF59E0B);
  static const gold = Color(0xFFF5B301);
  static const gradient = LinearGradient(
    colors: [navyDark, primary],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary, brightness: b),
    scaffoldBackgroundColor: dark ? const Color(0xFF0F1521) : const Color(0xFFF3F5F9),
  );
}

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

// ------------------------------------------------------------------ app bar
PreferredSizeWidget gradientAppBar(String title, {List<Widget>? actions}) => AppBar(
      title: Text(AppSettings.text(title), style: const TextStyle(fontWeight: FontWeight.w700)),
      foregroundColor: Colors.white,
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      actions: actions,
      flexibleSpace: Container(decoration: const BoxDecoration(gradient: AppColors.gradient)),
    );

/// Slide + fade page transition.
Route<T> slideRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0.08, 0), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    );

// ------------------------------------------------------------------ header
class GradientHeader extends StatelessWidget {
  final Widget child;
  const GradientHeader({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 14, 20, 26),
      decoration: const BoxDecoration(
        gradient: AppColors.gradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: child,
    );
  }
}

class InitialsAvatar extends StatelessWidget {
  final String name;
  final double size;
  const InitialsAvatar({super.key, required this.name, this.size = 46});

  @override
  Widget build(BuildContext context) {
    final t = name.trim();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withAlpha(45),
        border: Border.all(color: Colors.white.withAlpha(120), width: 1.5),
      ),
      child: Text(
        t.isEmpty ? '?' : t[0].toUpperCase(),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.42),
      ),
    );
  }
}

// ------------------------------------------------------------------ cards
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.only(bottom: 12),
    this.onTap,
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final radius = BorderRadius.circular(20);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: dark
            ? []
            : [const BoxShadow(color: Color(0x14101828), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Material(
        color: color ?? (dark ? const Color(0xFF182033) : Colors.white),
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Container(
          decoration: borderColor == null
              ? null
              : BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: borderColor!, width: 1.5),
                ),
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.icon, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
      child: Row(children: [
        if (icon != null) ...[Icon(icon, size: 20, color: AppColors.primary), const SizedBox(width: 8)],
        Expanded(
          child: Text(AppSettings.text(text), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

// -------------------------------------------------------------- animations
/// Fades and slides its child up when first shown. Use [index] to stagger lists.
class FadeSlideIn extends StatelessWidget {
  final Widget child;
  final int index;
  const FadeSlideIn({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + math.min(index, 8) * 70),
      curve: Curves.easeOutCubic,
      builder: (context, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 22), child: c),
      ),
      child: child,
    );
  }
}

/// Number that counts up smoothly whenever [value] changes.
class AnimatedNumber extends StatelessWidget {
  final num value;
  final TextStyle? style;
  final String suffix;
  const AnimatedNumber(this.value, {super.key, this.style, this.suffix = ''});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text('${v.round()}$suffix', style: style),
    );
  }
}

/// Soft pulsing dot (used for "live" indicators).
class PulseDot extends StatefulWidget {
  final Color color;
  final double size;
  const PulseDot({super.key, this.color = AppColors.green, this.size = 10});

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        return SizedBox(
          width: s * 2.4,
          height: s * 2.4,
          child: Stack(alignment: Alignment.center, children: [
            Container(
              width: s * (1 + 1.3 * t),
              height: s * (1 + 1.3 * t),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color.withAlpha(((1 - t) * 110).round()),
              ),
            ),
            Container(
              width: s,
              height: s,
              decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color),
            ),
          ]),
        );
      },
    );
  }
}

/// Gently floating icon with title/subtitle for empty lists.
class EmptyState extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const EmptyState({super.key, required this.icon, required this.title, required this.subtitle});

  @override
  State<EmptyState> createState() => _EmptyStateState();
}

class _EmptyStateState extends State<EmptyState> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedBuilder(
            animation: _c,
            builder: (context, child) => Transform.translate(
              offset: Offset(0, -10 * Curves.easeInOut.transform(_c.value)),
              child: child,
            ),
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary.withAlpha(28),
              ),
              child: Icon(widget.icon, size: 46, color: AppColors.primary),
            ),
          ),
          const SizedBox(height: 18),
          Text(AppSettings.text(widget.title),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(AppSettings.text(widget.subtitle),
              textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
        ]),
      ),
    );
  }
}

class RingProgress extends StatelessWidget {
  final double value; // 0..1
  final double size;
  final double stroke;
  final Color color;
  final Color? track;
  final Widget? child;
  const RingProgress({
    super.key,
    required this.value,
    this.size = 84,
    this.stroke = 9,
    this.color = AppColors.green,
    this.track,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final v = math.max(0.0, math.min(1.0, value));
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: v),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, val, _) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: val,
              strokeWidth: stroke,
              backgroundColor: track ?? color.withAlpha(40),
              color: color,
            ),
          ),
          if (child != null) child!,
        ]),
      ),
    );
  }
}

/// Explicit animation: an AnimationController + Tween shrink the ring from the remaining
/// time to zero (120 s for a full session). The controller uses vsync and is disposed.
class CountdownRing extends StatefulWidget {
  final DateTime expiry;
  final int totalSeconds;
  final double size;
  final Color color;
  final Color? track;
  final Color? textColor;
  final VoidCallback? onDone;
  final Widget? center;
  const CountdownRing({
    super.key,
    required this.expiry,
    this.totalSeconds = 120,
    this.size = 120,
    this.color = AppColors.primary,
    this.track,
    this.textColor,
    this.onDone,
    this.center,
  });

  @override
  State<CountdownRing> createState() => _CountdownRingState();
}

class _CountdownRingState extends State<CountdownRing> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  late Animation<double> _fraction;
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_fired) {
        _fired = true;
        widget.onDone?.call();
      }
    });
    _start();
  }

  void _start() {
    final leftMs = math.max(0, widget.expiry.difference(DateTime.now()).inMilliseconds);
    final startFraction = math.min(1.0, leftMs / (widget.totalSeconds * 1000));
    _fraction = Tween<double>(begin: startFraction, end: 0.0).animate(_c);
    _c.duration = Duration(milliseconds: math.max(1, leftMs));
    _fired = false;
    _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(CountdownRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expiry != widget.expiry) _start();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final msLeft = math.max(0, widget.expiry.difference(DateTime.now()).inMilliseconds);
          final secs = (msLeft / 1000).ceil();
          final m = (secs ~/ 60).toString().padLeft(2, '0');
          final s = (secs % 60).toString().padLeft(2, '0');
          final urgent = msLeft > 0 && msLeft <= 20000;
          final color = urgent ? AppColors.orange : widget.color;
          return SizedBox(
            width: widget.size,
            height: widget.size,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox(
                width: widget.size,
                height: widget.size,
                child: CircularProgressIndicator(
                  value: _fraction.value,
                  strokeWidth: widget.size * 0.07,
                  backgroundColor: widget.track ?? color.withAlpha(40),
                  color: color,
                ),
              ),
              widget.center ??
                  Text('$m:$s',
                      style: TextStyle(
                        fontSize: widget.size * 0.24,
                        fontWeight: FontWeight.w800,
                        color: widget.textColor ?? Theme.of(context).textTheme.titleLarge?.color,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      )),
            ]),
          );
        },
      ),
    );
  }
}

/// Explicit animation: a short horizontal shake (AnimationController + Tween) every time [trigger] increases.
class ShakeWidget extends StatefulWidget {
  final Widget child;
  final int trigger;
  const ShakeWidget({super.key, required this.child, required this.trigger});

  @override
  State<ShakeWidget> createState() => _ShakeWidgetState();
}

class _ShakeWidgetState extends State<ShakeWidget> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  late final Animation<double> _progress = Tween<double>(begin: 0.0, end: 1.0).animate(_c);

  @override
  void didUpdateWidget(ShakeWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger && widget.trigger > 0) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final t = _progress.value;
        final dx = math.sin(t * math.pi * 6) * 10 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}

// ----------------------------------------------------------------- buttons
class GradientButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool loading;
  final List<Color>? colors;
  const GradientButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.loading = false,
    this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final cs = colors ?? const [AppColors.primary];
    return AnimatedOpacity(
      opacity: (onPressed == null && !loading) ? 0.5 : 1,
      duration: const Duration(milliseconds: 200),
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          color: cs.first,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 8, offset: Offset(0, 3))],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: enabled ? onPressed : null,
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                    )
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      if (icon != null) ...[Icon(icon, color: Colors.white), const SizedBox(width: 8)],
                      Text(AppSettings.text(label),
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15, letterSpacing: 0.6)),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ inputs
class AppField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool obscure;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final TextCapitalization capitalization;
  final Widget? suffix;
  final TextStyle? style;
  final int? maxLines;
  final List<TextInputFormatter>? inputFormatters;
  final String? helper;
  const AppField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.obscure = false,
    this.keyboardType,
    this.validator,
    this.capitalization = TextCapitalization.none,
    this.suffix,
    this.style,
    this.maxLines = 1,
    this.inputFormatters,
    this.helper,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      validator: validator,
      textCapitalization: capitalization,
      style: style,
      maxLines: maxLines,
      inputFormatters: inputFormatters,
      decoration: InputDecoration(
        labelText: AppSettings.text(label),
        helperText: helper == null ? null : AppSettings.text(helper!),
        prefixIcon: Icon(icon),
        suffixIcon: suffix,
        filled: true,
        fillColor: isDark(context) ? const Color(0xFF202A40) : const Color(0xFFEEF1F7),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      ),
    );
  }
}

/// Two big selectable tiles: Student / Teacher.
class RoleSelector extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const RoleSelector({super.key, required this.value, required this.onChanged});

  Widget _tile(BuildContext context, String role, IconData icon, String label) {
    final sel = value == role;
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(role),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: sel ? AppColors.gradient : null,
            color: sel ? null : (isDark(context) ? const Color(0xFF202A40) : const Color(0xFFEEF1F7)),
          ),
          child: Column(children: [
            AnimatedScale(
              scale: sel ? 1.15 : 1,
              duration: const Duration(milliseconds: 220),
              child: Icon(icon, size: 28, color: sel ? Colors.white : AppColors.primary),
            ),
            const SizedBox(height: 4),
            Text(AppSettings.text(label),
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: sel ? Colors.white : Theme.of(context).textTheme.bodyMedium?.color)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        _tile(context, 'student', Icons.school_rounded, 'Student'),
        const SizedBox(width: 12),
        _tile(context, 'teacher', Icons.co_present_rounded, 'Teacher'),
      ]);
}

// ------------------------------------------------------------------ chips
class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = statusColorOf(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: c.withAlpha(32), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(statusIconOf(status), size: 14, color: c),
        const SizedBox(width: 4),
        Text(AppSettings.text(status[0].toUpperCase() + status.substring(1)),
            style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
      ]),
    );
  }
}

Color statusColorOf(String s) {
  switch (s) {
    case 'present':
      return AppColors.green;
    case 'rejected':
      return AppColors.red;
    case 'absent':
      return AppColors.orange;
    default:
      return Colors.blueGrey;
  }
}

IconData statusIconOf(String s) {
  switch (s) {
    case 'present':
      return Icons.check_circle_rounded;
    case 'rejected':
      return Icons.cancel_rounded;
    case 'absent':
      return Icons.remove_circle_rounded;
    default:
      return Icons.hourglass_top_rounded;
  }
}

/// Small colored square with an icon (leading widget for list cards).
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconBadge({super.key, required this.icon, this.color = AppColors.primary, this.size = 48});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color.withAlpha(30), borderRadius: BorderRadius.circular(14)),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}


/// University logo (white tile so it stays readable on dark headers).
class NctLogo extends StatelessWidget {
  final double height;
  final bool framed;
  const NctLogo({super.key, this.height = 44, this.framed = true});

  @override
  Widget build(BuildContext context) {
    final img = Image.asset(
      'assets/images/nct_logo.png',
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (c, e, st) => Icon(Icons.school_rounded, size: height * 0.8, color: AppColors.primary),
    );
    if (!framed) return img;
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: img,
    );
  }
}

/// Header used by the teacher and student home screens: logo, actions, greeting, optional bottom widget.
class HomeHeader extends StatelessWidget {
  final String greeting;
  final String name;
  final VoidCallback onProfile;
  final List<Widget> actions;
  final Widget? bottom;
  const HomeHeader({
    super.key,
    required this.greeting,
    required this.name,
    required this.onProfile,
    required this.actions,
    this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    return GradientHeader(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const NctLogo(height: 40), const Spacer(), ...actions]),
        const SizedBox(height: 16),
        GestureDetector(
          onTap: onProfile,
          behavior: HitTestBehavior.opaque,
          child: Row(children: [
            InitialsAvatar(name: name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(AppSettings.text(greeting), style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 13)),
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white70),
          ]),
        ),
        if (bottom != null) ...[const SizedBox(height: 18), bottom!],
      ]),
    );
  }
}
