import 'package:flutter/material.dart';
import '../../app_settings.dart';
import 'package:flutter/services.dart';

import '../../core/attendance_rules.dart';
import '../../models/models.dart';
import '../../repositories/interfaces.dart';
import '../../viewmodels/teacher_view_models.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';

/// Real-time view of a session: who is present / rejected / absent / still waiting.
class LiveDashboard extends StatefulWidget {
  final String sessionID;
  final DashboardViewModel? vm;
  const LiveDashboard({super.key, required this.sessionID, this.vm});

  @override
  State<LiveDashboard> createState() => _LiveDashboardState();
}

class _LiveDashboardState extends State<LiveDashboard> {
  late final DashboardViewModel _vm = widget.vm ?? _make();

  DashboardViewModel _make() {
    final d = AppDeps.current;
    return DashboardViewModel(widget.sessionID, d.sessions, d.classes, d.attendance);
  }

  @override
  void dispose() {
    if (widget.vm == null) _vm.dispose();
    super.dispose();
  }

  Widget _loading() =>
      Scaffold(appBar: gradientAppBar('Session'), body: const Center(child: CircularProgressIndicator()));

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SessionInfo?>(
      stream: _vm.session,
      builder: (context, sSnap) {
        if (sSnap.hasError) {
          return Scaffold(appBar: gradientAppBar('Session'), body: Center(child: Text('${sSnap.error}')));
        }
        final s = sSnap.data;
        if (s == null) return _loading();
        final now = DateTime.now();
        final expired = s.isExpiredAt(now);
        final closed = s.status == 'closed';
        if (expired && !closed) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _vm.closeIfNeeded(s, DateTime.now()));
        }
        return StreamBuilder<List<Enrollment>>(
          stream: _vm.studentsOf(s.classID),
          builder: (context, eSnap) => StreamBuilder<List<AttendanceRecord>>(
            stream: _vm.records,
            builder: (context, rSnap) {
              final err = eSnap.error ?? rSnap.error;
              if (err != null) return Scaffold(appBar: gradientAppBar('Session'), body: Center(child: Text('$err')));
              if (!eSnap.hasData || !rSnap.hasData) return _loading();
              final summary = summarizeSession(eSnap.data!, rSnap.data!, expired: expired);
              return ListenableBuilder(
                listenable: _vm,
                builder: (context, _) => _body(context, s, summary, expired, closed),
              );
            },
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, SessionInfo s, SessionSummary summary, bool expired, bool closed) {
    final board = s.isQuiz ? _vm.leaderboard(summary) : <StudentRow>[];
    final visible = _vm.visible(summary);
    return Scaffold(
      appBar: gradientAppBar('${s.className} • ${modeLabel(s.mode)}', actions: [
        IconButton(
          tooltip: AppSettings.text('Copy results as CSV'),
          icon: const Icon(Icons.copy_all_rounded),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: sessionCsv(summary)));
            showMsg(context, 'Results copied as CSV');
          },
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _topCard(context, s, expired, closed),
        const SizedBox(height: 14),
        FadeSlideIn(
          index: 1,
          child: Row(children: [
            Expanded(child: _StatTile('Present', summary.present, Icons.check_circle_rounded, AppColors.green)),
            const SizedBox(width: 8),
            Expanded(child: _StatTile('Rejected', summary.rejected, Icons.cancel_rounded, AppColors.red)),
            const SizedBox(width: 8),
            Expanded(child: _StatTile('Absent', summary.absent, Icons.remove_circle_rounded, AppColors.orange)),
            const SizedBox(width: 8),
            Expanded(child: _StatTile('Waiting', summary.waiting, Icons.hourglass_top_rounded, Colors.blueGrey)),
          ]),
        ),
        const SizedBox(height: 14),
        FadeSlideIn(
          index: 2,
          child: AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(AppSettings.text('Attendance rate'), style: TextStyle(fontWeight: FontWeight.w800)),
                const Spacer(),
                AnimatedNumber(summary.rate * 100,
                    suffix: '%',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: AppColors.green)),
              ]),
              const SizedBox(height: 10),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: summary.rate),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: v,
                    minHeight: 12,
                    color: AppColors.green,
                    backgroundColor: AppColors.green.withAlpha(36),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text('${summary.present} ${AppSettings.text('of')} ${summary.total} ${AppSettings.text('students present')}',
                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
              if (s.status == 'active') ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _vm.closing
                        ? null
                        : () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(AppSettings.text('Close session now?')),
                                content: Text(AppSettings.text('Students who did not submit will be marked absent.')),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppSettings.text('Cancel'))),
                                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(AppSettings.text('Close'))),
                                ],
                              ),
                            );
                            if (ok == true) await _vm.closeIfNeeded(s, DateTime.now(), force: true);
                          },
                    icon: _vm.closing
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.stop_circle_outlined),
                    label: Text(_vm.closing ? 'Closing...' : 'Close session now'),
                  ),
                ),
              ],
              if (_vm.closeError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_vm.closeError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ),
            ]),
          ),
        ),
        if (board.isNotEmpty) ...[
          const SectionTitle('Quiz results', icon: Icons.emoji_events_rounded),
          for (int i = 0; i < board.length; i++)
            FadeSlideIn(
              index: i,
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(children: [
                  Icon(Icons.emoji_events_rounded,
                      size: 30,
                      color: i == 0
                          ? AppColors.gold
                          : i == 1
                              ? Colors.blueGrey
                              : const Color(0xFFB4713B)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(board[i].student.studentName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  Text('${board[i].record!.quizScore}/5',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: AppColors.primary)),
                ]),
              ),
            ),
        ],
        const SectionTitle('Students', icon: Icons.groups_rounded),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final f in ['all', 'present', 'rejected', 'absent', 'waiting'])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(AppSettings.text(f[0].toUpperCase() + f.substring(1))),
                  selected: _vm.filter == f,
                  onSelected: (_) => _vm.setFilter(f),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        if (summary.rows.isEmpty)
          const EmptyState(
            icon: Icons.group_off_rounded,
            title: 'No students enrolled',
            subtitle: 'Students appear here after joining with the class ID.',
          )
        else if (visible.isEmpty)
          Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(AppSettings.text('Nobody in this filter'))))
        else
          for (int i = 0; i < visible.length; i++) _studentTile(context, visible[i], s.isQuiz, i),
        const SizedBox(height: 24),
      ]),
    );
  }

  Widget _topCard(BuildContext context, SessionInfo s, bool expired, bool closed) {
    return FadeSlideIn(
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: AppColors.gradient,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [BoxShadow(color: AppColors.primary.withAlpha(80), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: Row(children: [
          if (!expired)
            CountdownRing(
              expiry: s.expiryTime,
              size: 112,
              color: Colors.white,
              track: Colors.white24,
              textColor: Colors.white,
              onDone: () => setState(() {}),
            )
          else
            Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(36)),
              child: Icon(closed ? Icons.lock_rounded : Icons.sync_rounded, color: Colors.white, size: 48),
            ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (!expired) const PulseDot(color: Colors.white, size: 8),
                Text(AppSettings.text(!expired ? 'Session live' : (closed ? 'Session closed' : 'Closing...')),
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 8),
              _info(Icons.radar_rounded, '${AppSettings.text('Radius')} ${s.radius.round()} m'),
              const SizedBox(height: 4),
              _info(modeIcon(s.mode), AppSettings.text(modeLabel(s.mode))),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _info(IconData icon, String text) => Row(children: [
        Icon(icon, size: 16, color: Colors.white70),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(color: Colors.white70)),
      ]);

  Widget _studentTile(BuildContext context, StudentRow row, bool isQuiz, int i) {
    final rec = row.record;
    final parts = <String>[
      if (rec?.distance != null) '${rec!.distance!.round()} m',
      if (isQuiz && rec?.quizScore != null) 'Score ${rec!.quizScore}/5',
      if (rec?.mocked == true) 'Fake GPS detected',
    ];
    final name = row.student.studentName;
    return FadeSlideIn(
      index: i,
      child: AppCard(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          CircleAvatar(
            backgroundColor: statusColorOf(row.status).withAlpha(40),
            child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                style: TextStyle(color: statusColorOf(row.status), fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (parts.isNotEmpty)
                Text(parts.join(' • '), style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
            ]),
          ),
          StatusChip(row.status),
        ]),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  final Color color;
  const _StatTile(this.label, this.value, this.icon, this.color);

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      child: Column(children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(height: 4),
        AnimatedNumber(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color)),
        Text(AppSettings.text(label), style: const TextStyle(fontSize: 11)),
      ]),
    );
  }
}
