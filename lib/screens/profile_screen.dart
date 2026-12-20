import 'package:flutter/material.dart';
import '../app_settings.dart';

import '../core/attendance_rules.dart';
import '../models/models.dart';
import '../repositories/interfaces.dart';
import '../viewmodels/student_view_models.dart';
import '../widgets/common.dart';
import '../widgets/ui.dart';

/// Profile page shared by teachers and students.
class ProfileScreen extends StatefulWidget {
  final ProfileViewModel? vm;
  const ProfileScreen({super.key, this.vm});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final ProfileViewModel _vm = widget.vm ?? _make();
  final _name = TextEditingController();
  final _sid = TextEditingController();
  bool _editing = false;

  ProfileViewModel _make() {
    final d = AppDeps.current;
    return ProfileViewModel(d.classes, d.sessions, d.attendance, d.auth);
  }

  @override
  void dispose() {
    if (widget.vm == null) _vm.dispose();
    super.dispose();
  }

  void _startEdit(AppUser u) {
    _name.text = u.name;
    _sid.text = u.studentID;
    setState(() => _editing = true);
  }

  Future<void> _save(bool isStudent) async {
    final err = await _vm.save(_name.text, isStudent ? _sid.text : null);
    if (!mounted) return;
    if (err != null) {
      showMsg(context, err, error: true);
    } else {
      setState(() => _editing = false);
      showMsg(context, 'Profile updated');
    }
  }

  Future<void> _reset() async {
    final err = await _vm.resetPassword();
    if (!mounted) return;
    showMsg(context, err ?? 'Reset link sent to ${_vm.email}', error: err != null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: gradientAppBar('My profile'),
      body: StreamBuilder<AppUser?>(
        stream: _vm.user,
        builder: (context, snap) {
          if (!snap.hasData || snap.data == null) return const Center(child: CircularProgressIndicator());
          final u = snap.data!;
          return ListenableBuilder(listenable: _vm, builder: (context, _) => _body(context, u));
        },
      ),
    );
  }

  Widget _body(BuildContext context, AppUser u) {
    final isStudent = u.isStudent;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          FadeSlideIn(
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(children: [
                Container(
                  width: 92,
                  height: 92,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary,
                    border: Border.all(color: AppColors.accent, width: 3),
                  ),
                  child: Text(u.name.isEmpty ? '?' : u.name[0].toUpperCase(),
                      style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 14),
                Text(u.name.isEmpty ? 'No name' : u.name,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration:
                      BoxDecoration(color: AppColors.primary.withAlpha(30), borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(isStudent ? Icons.school_rounded : Icons.co_present_rounded,
                        size: 16, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Text(AppSettings.text(isStudent ? 'Student' : 'Teacher'),
                        style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ]),
            ),
          ),
          FadeSlideIn(index: 1, child: isStudent ? _studentStats() : _teacherStats()),
          const SectionTitle('Personal information', icon: Icons.badge_rounded),
          FadeSlideIn(
            index: 2,
            child: AppCard(
              child: _editing
                  ? Column(children: [
                      AppField(controller: _name, label: 'Full name', icon: Icons.person_rounded),
                      if (isStudent) ...[
                        const SizedBox(height: 12),
                        AppField(controller: _sid, label: 'Student ID', icon: Icons.badge_rounded),
                      ],
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _vm.busy ? null : () => setState(() => _editing = false),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(50),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: Text(AppSettings.text('Cancel')),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: GradientButton(
                            label: 'SAVE',
                            icon: Icons.check_rounded,
                            loading: _vm.busy,
                            onPressed: () => _save(isStudent),
                          ),
                        ),
                      ]),
                    ])
                  : Column(children: [
                      _row(Icons.person_rounded, 'Full name', u.name),
                      const Divider(height: 24),
                      _row(Icons.email_rounded, 'Email', u.email),
                      if (isStudent) ...[
                        const Divider(height: 24),
                        _row(Icons.badge_rounded, 'Student ID', u.studentID),
                      ],
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: () => _startEdit(u),
                        icon: const Icon(Icons.edit_rounded),
                        label: Text(AppSettings.text('Edit profile')),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ]),
            ),
          ),
          const SectionTitle('Account', icon: Icons.lock_rounded),
          FadeSlideIn(
            index: 3,
            child: AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                if (_vm.canChangePassword)
                  ListTile(
                    leading: const IconBadge(icon: Icons.key_rounded, size: 40),
                    title: Text(AppSettings.text('Change password'), style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(AppSettings.text('We email you a reset link')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _reset,
                  ),
                ListTile(
                  leading: const IconBadge(icon: Icons.logout_rounded, color: AppColors.red, size: 40),
                  title: Text(AppSettings.text('Logout'), style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.red)),
                  onTap: () async {
                    await _vm.signOut();
                    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                ),
              ]),
            ),
          ),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Row(children: [
      IconBadge(icon: icon, size: 40),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(AppSettings.text(label), style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
          const SizedBox(height: 2),
          Text(value.isEmpty ? '-' : value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        ]),
      ),
    ]);
  }

  Widget _teacherStats() => StreamBuilder<List<ClassInfo>>(
        stream: _vm.teacherClasses,
        builder: (context, cs) => StreamBuilder<List<SessionInfo>>(
          stream: _vm.teacherSessions,
          builder: (context, ss) => Row(children: [
            _StatBox(Icons.class_rounded, 'Classes', cs.data?.length ?? 0, AppColors.primary),
            const SizedBox(width: 10),
            _StatBox(Icons.event_available_rounded, 'Sessions', ss.data?.length ?? 0, AppColors.accent),
          ]),
        ),
      );

  Widget _studentStats() => StreamBuilder<List<Enrollment>>(
        stream: _vm.enrollments,
        builder: (context, es) => StreamBuilder<List<AttendanceRecord>>(
          stream: _vm.records,
          builder: (context, rs) {
            final stats = attendanceStats(rs.data ?? []);
            return Row(children: [
              _StatBox(Icons.class_rounded, 'Classes', es.data?.length ?? 0, AppColors.primary),
              const SizedBox(width: 10),
              _StatBox(Icons.check_circle_rounded, 'Present', stats.present, AppColors.green),
              const SizedBox(width: 10),
              _StatBox(Icons.percent_rounded, 'Attendance', (stats.rate * 100).round(), AppColors.accent,
                  suffix: '%'),
            ]);
          },
        ),
      );
}

class _StatBox extends StatelessWidget {
  final IconData icon;
  final String label;
  final num value;
  final String suffix;
  final Color color;
  const _StatBox(this.icon, this.label, this.value, this.color, {this.suffix = ''});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AppCard(
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        child: Column(children: [
          Icon(icon, color: color),
          const SizedBox(height: 4),
          AnimatedNumber(value,
              suffix: suffix, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color)),
          Text(AppSettings.text(label), style: const TextStyle(fontSize: 12)),
        ]),
      ),
    );
  }
}
