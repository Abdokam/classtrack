import 'package:flutter/material.dart';
import '../../app_settings.dart';
import 'package:flutter/services.dart';

import '../../core/attendance_rules.dart';
import '../../models/models.dart';
import '../../repositories/interfaces.dart';
import '../../viewmodels/teacher_view_models.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';

/// Basic report for one class: per-student present / rejected / absent counts and attendance %.
class ClassReportScreen extends StatefulWidget {
  final String classID;
  final String className;
  final ReportViewModel? vm;
  const ClassReportScreen({super.key, required this.classID, required this.className, this.vm});

  @override
  State<ClassReportScreen> createState() => _ClassReportScreenState();
}

class _ClassReportScreenState extends State<ClassReportScreen> {
  late final ReportViewModel _vm = widget.vm ?? _make();

  ReportViewModel _make() {
    final d = AppDeps.current;
    return ReportViewModel(widget.classID, d.classes, d.sessions, d.attendance);
  }

  @override
  void dispose() {
    if (widget.vm == null) _vm.dispose();
    super.dispose();
  }

  Widget _wait() => Scaffold(appBar: gradientAppBar('Report'), body: const Center(child: CircularProgressIndicator()));

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Enrollment>>(
      stream: _vm.students,
      builder: (context, eSnap) => StreamBuilder<List<SessionInfo>>(
        stream: _vm.sessions,
        builder: (context, sSnap) => StreamBuilder<List<AttendanceRecord>>(
          stream: _vm.records,
          builder: (context, rSnap) {
            final err = eSnap.error ?? sSnap.error ?? rSnap.error;
            if (err != null) return Scaffold(appBar: gradientAppBar('Report'), body: Center(child: Text('$err')));
            if (!eSnap.hasData || !sSnap.hasData || !rSnap.hasData) return _wait();
            final rows = _vm.rows(eSnap.data!, sSnap.data!, rSnap.data!);
            final finished = sSnap.data!.where((s) => s.isExpiredAt(DateTime.now())).length;
            final avg = rows.isEmpty ? 0 : (rows.fold<int>(0, (n, r) => n + r.percent) / rows.length).round();
            return Scaffold(
              appBar: gradientAppBar('Report • ${widget.className}', actions: [
                IconButton(
                  tooltip: AppSettings.text('Copy as CSV'),
                  icon: const Icon(Icons.copy_all_rounded),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: reportCsv(rows)));
                    showMsg(context, 'Report copied as CSV');
                  },
                ),
              ]),
              body: ListView(padding: const EdgeInsets.all(16), children: [
                FadeSlideIn(
                  child: AppCard(
                    child: Row(children: [
                      RingProgress(
                        value: avg / 100,
                        size: 92,
                        color: avg >= 75 ? AppColors.green : AppColors.orange,
                        child: AnimatedNumber(avg,
                            suffix: '%', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(AppSettings.text('Class average'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          const SizedBox(height: 6),
                          Text('${AppSettings.text('Finished sessions')}: $finished', style: TextStyle(color: Theme.of(context).hintColor)),
                          Text('${AppSettings.text('Students')}: ${rows.length}', style: TextStyle(color: Theme.of(context).hintColor)),
                        ]),
                      ),
                    ]),
                  ),
                ),
                const SectionTitle('Students', icon: Icons.groups_rounded),
                if (rows.isEmpty)
                  const EmptyState(
                    icon: Icons.group_off_rounded,
                    title: 'No students yet',
                    subtitle: 'The report fills up as students join and attend sessions.',
                  ),
                for (int i = 0; i < rows.length; i++) FadeSlideIn(index: i, child: _row(context, rows[i])),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _row(BuildContext context, ReportRow r) {
    final pct = r.percent;
    final color = pct >= 75 ? AppColors.green : (pct >= 50 ? AppColors.orange : AppColors.red);
    return AppCard(
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(children: [
        Row(children: [
          CircleAvatar(
            backgroundColor: color.withAlpha(36),
            child: Text(r.name.isEmpty ? '?' : r.name[0].toUpperCase(),
                style: TextStyle(color: color, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700))),
          Text('$pct%', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: color)),
        ]),
        const SizedBox(height: 10),
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: pct / 100),
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(value: v, minHeight: 8, color: color, backgroundColor: color.withAlpha(36)),
          ),
        ),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('${AppSettings.text('Present')} ${r.present}', style: const TextStyle(color: AppColors.green, fontSize: 12)),
          Text('${AppSettings.text('Rejected')} ${r.rejected}', style: const TextStyle(color: AppColors.red, fontSize: 12)),
          Text('${AppSettings.text('Absent')} ${r.absent}', style: const TextStyle(color: AppColors.orange, fontSize: 12)),
        ]),
      ]),
    );
  }
}
