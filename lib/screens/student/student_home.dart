import 'package:flutter/material.dart';
import '../../app_settings.dart';

import '../../core/attendance_rules.dart';
import '../../models/models.dart';
import '../../repositories/interfaces.dart';
import '../../viewmodels/student_view_models.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';
import '../profile_screen.dart';
import 'punch_in_screen.dart';
import 'quiz_screen.dart';
import 'student_history_screen.dart';

class StudentHome extends StatefulWidget {
  final StudentHomeViewModel? vm;
  const StudentHome({super.key, this.vm});

  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  late final StudentHomeViewModel _vm = widget.vm ?? _make();

  StudentHomeViewModel _make() {
    final d = AppDeps.current;
    return StudentHomeViewModel(d.classes, d.sessions, d.attendance);
  }

  @override
  void dispose() {
    if (widget.vm == null) _vm.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(AppSettings.text('Join a class'), style: TextStyle(fontWeight: FontWeight.w800)),
        content: AppField(
          controller: code,
          label: 'Class ID',
          icon: Icons.vpn_key_rounded,
          capitalization: TextCapitalization.characters,
          style: const TextStyle(letterSpacing: 4, fontWeight: FontWeight.w800, fontSize: 18),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppSettings.text('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(AppSettings.text('Join'))),
        ],
      ),
    );
    if (ok != true) return;
    final err = await _vm.join(code.text);
    if (!mounted) return;
    showMsg(context, err ?? 'Joined ${_vm.lastJoinedName}', error: err != null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _join,
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.navyDark,
        icon: const Icon(Icons.group_add_rounded),
        label: Text(AppSettings.text('Join class'), style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: StreamBuilder<List<Enrollment>>(
        stream: _vm.enrollments,
        builder: (context, snap) {
          final classes = snap.data ?? [];
          final ids = classes.map((c) => c.classID).toList();
          return ListView(padding: EdgeInsets.zero, children: [
            _Header(vm: _vm),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 90),
              child: Builder(builder: (context) {
                if (snap.hasError) return Center(child: Text('${snap.error}'));
                if (!snap.hasData) {
                  return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
                }
                if (classes.isEmpty) {
                  return const EmptyState(
                    icon: Icons.school_rounded,
                    title: 'No classes yet',
                    subtitle: 'Tap "Join class" and enter the class ID your teacher shared.',
                  );
                }
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SectionTitle('My classes', icon: Icons.class_rounded),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    for (int i = 0; i < classes.length; i++)
                      FadeSlideIn(
                        index: i,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withAlpha(26),
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.menu_book_rounded, size: 16, color: AppColors.primary),
                            const SizedBox(width: 6),
                            Text(classes[i].className,
                                style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary)),
                          ]),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 18),
                  const SectionTitle('Attendance sessions', icon: Icons.sensors_rounded),
                  _Sessions(vm: _vm, ids: ids),
                ]);
              }),
            ),
          ]);
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final StudentHomeViewModel vm;
  const _Header({required this.vm});

  @override
  Widget build(BuildContext context) {
    void openProfile() => Navigator.push(context, slideRoute(const ProfileScreen()));
    return StreamBuilder<AppUser?>(
      stream: vm.user,
      builder: (context, snap) {
        final name = snap.data?.name ?? '';
        return HomeHeader(
          greeting: 'Hi there,',
          name: name.isEmpty ? 'Student' : name,
          onProfile: openProfile,
          actions: [
            IconButton(
              tooltip: 'My attendance history',
              icon: const Icon(Icons.history_rounded, color: Colors.white),
              onPressed: () => Navigator.push(context, slideRoute(const StudentHistoryScreen())),
            ),
            IconButton(
              tooltip: 'Profile',
              icon: const Icon(Icons.person_rounded, color: Colors.white),
              onPressed: openProfile,
            ),
          ],
          bottom: StreamBuilder<List<AttendanceRecord>>(
            stream: vm.records,
            builder: (context, rs) {
              final stats = attendanceStats(rs.data ?? []);
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  RingProgress(
                    value: stats.rate,
                    size: 72,
                    stroke: 8,
                    color: AppColors.accent,
                    track: Colors.white24,
                    child: AnimatedNumber(stats.rate * 100,
                        suffix: '%', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(AppSettings.text('My attendance'),
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 2),
                      Text('${AppSettings.text('Present in')} ${stats.present} ${AppSettings.text('of')} ${stats.total} ${AppSettings.text('sessions')}',
                          style: TextStyle(color: Colors.white.withAlpha(215), fontSize: 13)),
                      const SizedBox(height: 6),
                      Row(children: [
                        const Icon(Icons.local_fire_department_rounded, size: 16, color: AppColors.accent),
                        const SizedBox(width: 4),
                        Text('${stats.streak} ${AppSettings.text('in a row')}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                      ]),
                    ]),
                  ),
                ]),
              );
            },
          ),
        );
      },
    );
  }
}

class _Sessions extends StatefulWidget {
  final StudentHomeViewModel vm;
  final List<String> ids;
  const _Sessions({required this.vm, required this.ids});

  @override
  State<_Sessions> createState() => _SessionsState();
}

class _SessionsState extends State<_Sessions> {
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SessionInfo>>(
      stream: widget.vm.sessionsFor(widget.ids),
      builder: (context, sSnap) {
        if (!sSnap.hasData) {
          return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());
        }
        // Every enrolled student SEES the session, wherever he is (assignment rule). Only recording is location-gated.
        final active = widget.vm.activeOnly(sSnap.data!, DateTime.now());
        // Implicit animation: the banner switches smoothly between "Session Active" and "no session".
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: active.isEmpty
              ? const EmptyState(
                  key: ValueKey('none'),
                  icon: Icons.wifi_tethering_off_rounded,
                  title: 'No active sessions',
                  subtitle: 'When your teacher starts attendance, it appears here instantly.',
                )
              : Column(key: const ValueKey('active'), children: [
                  _ActiveBanner(count: active.length),
                  for (int i = 0; i < active.length; i++) _tile(context, active[i], i),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      'You can see a session from anywhere, but you are only marked present when you are inside the allowed area.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
                    ),
                  ),
                ]),
        );
      },
    );
  }

  Widget _tile(BuildContext context, SessionInfo s, int i) {
    return FadeSlideIn(
      index: i,
      child: AppCard(
        borderColor: AppColors.green.withAlpha(150),
        onTap: () => Navigator.push(
          context,
          slideRoute(s.isQuiz ? QuizScreen(session: s) : PunchInScreen(session: s)),
        ),
        child: Row(children: [
          IconBadge(icon: modeIcon(s.mode), color: AppColors.green),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.className,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('${AppSettings.text(modeLabel(s.mode))} • ${AppSettings.text('Radius')} ${s.radius.round()} m',
                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
              const SizedBox(height: 2),
              Text(AppSettings.text(s.isQuiz ? 'Tap to start the quiz' : 'Tap to punch in'),
                  style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
          ),
          CountdownRing(
            expiry: s.expiryTime,
            size: 62,
            color: AppColors.green,
            onDone: () {
              if (mounted) setState(() {});
            },
          ),
        ]),
      ),
    );
  }
}

class _ActiveBanner extends StatelessWidget {
  final int count;
  const _ActiveBanner({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: AppColors.green.withAlpha(30), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        const PulseDot(size: 8),
        const SizedBox(width: 6),
        Text(AppSettings.text('Session Active'), style: TextStyle(color: AppColors.green, fontWeight: FontWeight.w800)),
        const Spacer(),
              Text(count == 1 ? '1 ${AppSettings.text('session')}' : '$count ${AppSettings.text('sessions')}', style: const TextStyle(color: AppColors.green)),
      ]),
    );
  }
}
