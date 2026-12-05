import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/db_service.dart';
import '../widgets/common.dart';
import '../widgets/ui.dart';

/// Profile page shared by teachers and students.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _name = TextEditingController();
  final _sid = TextEditingController();
  bool _editing = false;
  bool _busy = false;

  void _startEdit(Map<String, dynamic> u) {
    _name.text = '${u['name'] ?? ''}';
    _sid.text = '${u['studentID'] ?? ''}';
    setState(() => _editing = true);
  }

  Future<void> _save(bool isStudent) async {
    if (_name.text.trim().isEmpty) return showMsg(context, 'Name cannot be empty', error: true);
    if (isStudent && _sid.text.trim().isEmpty) return showMsg(context, 'Student ID cannot be empty', error: true);
    setState(() => _busy = true);
    try {
      await Db.updateProfile(name: _name.text.trim(), studentID: isStudent ? _sid.text.trim() : null);
      if (mounted) {
        setState(() => _editing = false);
        showMsg(context, 'Profile updated');
      }
    } catch (e) {
      if (mounted) showMsg(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _resetPassword(String email) async {
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (mounted) showMsg(context, 'Reset link sent to $email');
    } catch (e) {
      if (mounted) showMsg(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    final authUser = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: gradientAppBar('My profile'),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: db.collection('users').doc(Db.uid).snapshots(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final u = snap.data!.data() ?? {};
          final isStudent = u['role'] == 'student';
          final name = '${u['name'] ?? ''}';
          final email = '${u['email'] ?? authUser?.email ?? ''}';
          final hasPassword = authUser?.providerData.any((p) => p.providerId == 'password') ?? false;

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
                        child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                            style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 14),
                      Text(name.isEmpty ? 'No name' : name,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                            color: AppColors.primary.withAlpha(30), borderRadius: BorderRadius.circular(20)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(isStudent ? Icons.school_rounded : Icons.co_present_rounded,
                              size: 16, color: AppColors.primary),
                          const SizedBox(width: 6),
                          Text(isStudent ? 'Student' : 'Teacher',
                              style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                      const SizedBox(height: 16),
                      const NctLogo(height: 54, framed: false),
                    ]),
                  ),
                ),
                FadeSlideIn(index: 1, child: isStudent ? const _StudentStats() : const _TeacherStats()),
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
                                  onPressed: _busy ? null : () => setState(() => _editing = false),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(50),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  ),
                                  child: const Text('Cancel'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 2,
                                child: GradientButton(
                                  label: 'SAVE',
                                  icon: Icons.check_rounded,
                                  loading: _busy,
                                  onPressed: () => _save(isStudent),
                                ),
                              ),
                            ]),
                          ])
                        : Column(children: [
                            _row(Icons.person_rounded, 'Full name', name),
                            const Divider(height: 24),
                            _row(Icons.email_rounded, 'Email', email),
                            if (isStudent) ...[
                              const Divider(height: 24),
                              _row(Icons.badge_rounded, 'Student ID', '${u['studentID'] ?? ''}'),
                            ],
                            const SizedBox(height: 14),
                            OutlinedButton.icon(
                              onPressed: () => _startEdit(u),
                              icon: const Icon(Icons.edit_rounded),
                              label: const Text('Edit profile'),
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
                      if (hasPassword)
                        ListTile(
                          leading: const IconBadge(icon: Icons.key_rounded, size: 40),
                          title: const Text('Change password', style: TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: const Text('We email you a reset link'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _resetPassword(email),
                        ),
                      ListTile(
                        leading: const IconBadge(icon: Icons.logout_rounded, color: AppColors.red, size: 40),
                        title: const Text('Logout',
                            style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.red)),
                        onTap: () async {
                          await FirebaseAuth.instance.signOut();
                          if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                        },
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 24),
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Row(children: [
      IconBadge(icon: icon, size: 40),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
          const SizedBox(height: 2),
          Text(value.isEmpty ? '-' : value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        ]),
      ),
    ]);
  }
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
          AnimatedNumber(value, suffix: suffix, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color)),
          Text(label, style: const TextStyle(fontSize: 12)),
        ]),
      ),
    );
  }
}

class _TeacherStats extends StatelessWidget {
  const _TeacherStats();

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('classes').where('teacherID', isEqualTo: Db.uid).snapshots(),
        builder: (context, cs) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: db.collection('attendance_sessions').where('teacherID', isEqualTo: Db.uid).snapshots(),
          builder: (context, ss) => Row(children: [
            _StatBox(Icons.class_rounded, 'Classes', cs.data?.docs.length ?? 0, AppColors.primary),
            const SizedBox(width: 10),
            _StatBox(Icons.event_available_rounded, 'Sessions', ss.data?.docs.length ?? 0, AppColors.accent),
          ]),
        ),
      ),
    );
  }
}

class _StudentStats extends StatelessWidget {
  const _StudentStats();

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('enrollments').where('studentID', isEqualTo: Db.uid).snapshots(),
        builder: (context, es) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: db.collection('attendance_records').where('studentID', isEqualTo: Db.uid).snapshots(),
          builder: (context, rs) {
            final recs = rs.data?.docs.map((d) => d.data()).toList() ?? [];
            final present = recs.where((r) => r['status'] == 'present').length;
            final rate = recs.isEmpty ? 0 : (present * 100 / recs.length).round();
            return Row(children: [
              _StatBox(Icons.class_rounded, 'Classes', es.data?.docs.length ?? 0, AppColors.primary),
              const SizedBox(width: 10),
              _StatBox(Icons.check_circle_rounded, 'Present', present, AppColors.green),
              const SizedBox(width: 10),
              _StatBox(Icons.percent_rounded, 'Attendance', rate, AppColors.accent, suffix: '%'),
            ]);
          },
        ),
      ),
    );
  }
}
