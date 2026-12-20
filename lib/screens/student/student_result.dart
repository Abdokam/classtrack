import 'package:flutter/material.dart';

import '../../app_settings.dart';
import '../../core/attendance_rules.dart';
import '../../models/models.dart';
import '../../widgets/ui.dart';

/// Animated card showing the backend's answer for an attendance attempt.
class ResultCard extends StatelessWidget {
  final AttendanceResult result;
  const ResultCard({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final ok = result.accepted;
    final color = ok ? AppColors.green : AppColors.red;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
      borderColor: color.withAlpha(120),
      child: Column(children: [
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: 800),
          curve: Curves.elasticOut,
          builder: (context, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: ok
                    ? const [Color(0xFF22C55E), Color(0xFF15803D)]
                    : const [Color(0xFFF87171), Color(0xFFB91C1C)],
              ),
              boxShadow: [BoxShadow(color: color.withAlpha(90), blurRadius: 24, offset: const Offset(0, 8))],
            ),
            child: Icon(ok ? Icons.check_rounded : Icons.close_rounded, color: Colors.white, size: 56),
          ),
        ),
        const SizedBox(height: 18),
        FadeSlideIn(
          child: Text(AppSettings.text(reasonTitle(result.reason)),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: color, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 8),
        FadeSlideIn(index: 1, child: Text(AppSettings.text(result.message), textAlign: TextAlign.center)),
        const SizedBox(height: 16),
        FadeSlideIn(
          index: 2,
          child: Wrap(spacing: 10, runSpacing: 8, alignment: WrapAlignment.center, children: [
            if (result.distance != null)
              _Pill(Icons.social_distance_rounded, '${result.distance!.round()} m away', color),
            if (result.score != null) _Pill(Icons.emoji_events_rounded, 'Score ${result.score}/5', AppColors.gold),
          ]),
        ),
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _Pill(this.icon, this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: color.withAlpha(30), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(AppSettings.text(text), style: TextStyle(color: color, fontWeight: FontWeight.w700)),
        ]),
      );
}
