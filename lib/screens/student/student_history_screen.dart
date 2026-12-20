import 'package:flutter/material.dart';
import '../../app_settings.dart';

import '../../core/attendance_rules.dart';
import '../../models/models.dart';
import '../../repositories/interfaces.dart';
import '../../viewmodels/student_view_models.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';

/// The student's own attendance history (read-only; records are written by the backend).
class StudentHistoryScreen extends StatefulWidget {
  final HistoryViewModel? vm;
  const StudentHistoryScreen({super.key, this.vm});

  @override
  State<StudentHistoryScreen> createState() => _StudentHistoryScreenState();
}

class _StudentHistoryScreenState extends State<StudentHistoryScreen> {
  late final HistoryViewModel _vm = widget.vm ?? HistoryViewModel(AppDeps.current.attendance);

  @override
  void dispose() {
    if (widget.vm == null) _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: gradientAppBar('My attendance history'),
      body: StreamBuilder<List<AttendanceRecord>>(
        stream: _vm.records,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.history_toggle_off_rounded,
              title: 'No records yet',
              subtitle: 'Your attendance will show up here after your first session.',
            );
          }
          final stats = attendanceStats(list);
          return ListView(padding: const EdgeInsets.all(16), children: [
            FadeSlideIn(
              child: AppCard(
                child: Row(children: [
                  RingProgress(
                    value: stats.rate,
                    size: 84,
                    color: stats.rate >= 0.75 ? AppColors.green : AppColors.orange,
                    child: AnimatedNumber(stats.rate * 100,
                        suffix: '%', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(AppSettings.text('Overall attendance'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text('${AppSettings.text('Present in')} ${stats.present} ${AppSettings.text('of')} ${stats.total} ${AppSettings.text('sessions')}',
                          style: TextStyle(color: Theme.of(context).hintColor)),
                    ]),
                  ),
                ]),
              ),
            ),
            const SectionTitle('Sessions', icon: Icons.event_note_rounded),
            for (int i = 0; i < list.length; i++) FadeSlideIn(index: i, child: _tile(context, list[i])),
          ]);
        },
      ),
    );
  }

  Widget _tile(BuildContext context, AttendanceRecord r) {
    final ts = r.timestamp;
    final parts = <String>[
      AppSettings.text(modeLabel(r.mode)),
      if (ts != null) fmtDateTime(ts),
      if (r.distance != null) '${AppSettings.text('Distance')} ${r.distance!.round()} m',
      if (r.quizScore != null) '${AppSettings.text('Score')} ${r.quizScore}/5',
    ];
    return AppCard(
      margin: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        IconBadge(icon: statusIconOf(r.status), color: statusColorOf(r.status), size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(AppSettings.text(r.className.isEmpty ? 'Class' : r.className), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(parts.join(' • '), style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
          ]),
        ),
        StatusChip(r.status),
      ]),
    );
  }
}
