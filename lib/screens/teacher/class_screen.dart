import 'package:flutter/material.dart';
import '../../app_settings.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../repositories/interfaces.dart';
import '../../viewmodels/teacher_view_models.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';
import 'class_report_screen.dart';
import 'live_dashboard.dart';
import 'start_session_screen.dart';

class ClassScreen extends StatefulWidget {
  final ClassInfo info;
  final ClassViewModel? vm;
  const ClassScreen({super.key, required this.info, this.vm});

  @override
  State<ClassScreen> createState() => _ClassScreenState();
}

class _ClassScreenState extends State<ClassScreen> {
  late final ClassViewModel _vm = widget.vm ?? _make();

  ClassViewModel _make() {
    final d = AppDeps.current;
    return ClassViewModel(widget.info.id, d.classes, d.sessions);
  }

  @override
  void dispose() {
    if (widget.vm == null) _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        GradientHeader(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                onPressed: () => Navigator.maybePop(context),
              ),
              Expanded(
                child: Text(info.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              ),
            ]),
            if (info.semester.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(info.semester, style: TextStyle(color: Colors.white.withAlpha(210))),
              ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
              decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(AppSettings.text('CLASS ID'),
                        style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 11, letterSpacing: 1.5)),
                    const SizedBox(height: 2),
                    Text(info.joinCode,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 6)),
                  ]),
                ),
                IconButton(
                  tooltip: AppSettings.text('Copy class ID'),
                  icon: const Icon(Icons.copy_rounded, color: Colors.white),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: info.joinCode));
                    showMsg(context, 'Class ID copied');
                  },
                ),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FadeSlideIn(
              child: GradientButton(
                label: 'START ATTENDANCE',
                icon: Icons.play_arrow_rounded,
                onPressed: () => Navigator.push(
                    context, slideRoute(StartSessionScreen(classID: info.id, className: info.name))),
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 1,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.bar_chart_rounded),
                label: Text(AppSettings.text('Attendance report')),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: () => Navigator.push(
                    context, slideRoute(ClassReportScreen(classID: info.id, className: info.name))),
              ),
            ),
            const SizedBox(height: 18),
            StreamBuilder<List<Enrollment>>(
              stream: _vm.students,
              builder: (context, snap) {
                final list = snap.data ?? [];
                return FadeSlideIn(
                  index: 2,
                  child: AppCard(
                    padding: EdgeInsets.zero,
                    child: Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        leading: const IconBadge(icon: Icons.groups_rounded, size: 40),
                        title: Text('${AppSettings.text('Enrolled students:')} ${list.length}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        children: list.isEmpty
                            ? [
                                Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Text(AppSettings.text('Nobody joined yet. Share the class ID with your students.')),
                                )
                              ]
                            : list
                                .map((e) => ListTile(
                                      dense: true,
                                      leading: CircleAvatar(
                                        radius: 16,
                                        backgroundColor: AppColors.primary.withAlpha(30),
                                        child: Text(e.studentName.isEmpty ? '?' : e.studentName[0].toUpperCase(),
                                            style: const TextStyle(
                                                color: AppColors.primary, fontWeight: FontWeight.w800)),
                                      ),
                                      title: Text(e.studentName),
                                      subtitle: Text('${AppSettings.text('Student ID')}: ${e.universityID}'),
                                    ))
                                .toList(),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SectionTitle('Session history', icon: Icons.history_rounded),
            StreamBuilder<List<SessionInfo>>(
              stream: _vm.sessions,
              builder: (context, snap) {
                if (snap.hasError) return Text('${snap.error}');
                if (!snap.hasData) {
                  return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());
                }
                final list = snap.data!;
                _vm.autoClose(list, DateTime.now());
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.event_busy_rounded,
                    title: 'No sessions yet',
                    subtitle: 'Start your first attendance session above.',
                  );
                }
                return Column(children: [
                  for (int i = 0; i < list.length; i++) _sessionTile(context, list[i], i),
                ]);
              },
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _sessionTile(BuildContext context, SessionInfo s, int i) {
    final live = s.isActiveAt(DateTime.now());
    return FadeSlideIn(
      index: i,
      child: AppCard(
        onTap: () => Navigator.push(context, slideRoute(LiveDashboard(sessionID: s.id))),
        child: Row(children: [
          IconBadge(icon: modeIcon(s.mode), color: live ? AppColors.green : AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${AppSettings.text(modeLabel(s.mode))} • ${fmtDateTime(s.startTime)}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('${AppSettings.text('Radius')} ${s.radius.round()} m', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
            ]),
          ),
          if (live) ...[
            const PulseDot(size: 8),
            Text(AppSettings.text('Live'), style: TextStyle(color: AppColors.green, fontWeight: FontWeight.w800)),
          ] else
            Text(AppSettings.text('Closed'), style: TextStyle(color: Theme.of(context).hintColor)),
          const Icon(Icons.chevron_right_rounded),
        ]),
      ),
    );
  }
}
