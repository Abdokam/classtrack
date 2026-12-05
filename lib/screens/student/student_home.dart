import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../services/db_service.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';
import '../profile_screen.dart';
import 'punch_in_screen.dart';
import 'quiz_screen.dart';
import 'student_history_screen.dart';

class StudentHome extends StatelessWidget {
  const StudentHome({super.key});

  Future<void> _join(BuildContext context) async {
    final code = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Join a class', style: TextStyle(fontWeight: FontWeight.w800)),
        content: AppField(
          controller: code,
          label: 'Class ID',
          icon: Icons.vpn_key_rounded,
          capitalization: TextCapitalization.characters,
          style: const TextStyle(letterSpacing: 4, fontWeight: FontWeight.w800, fontSize: 18),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Join')),
        ],
      ),
    );
    if (ok != true || code.text.trim().isEmpty) return;
    try {
      final name = await Db.joinClass(code.text.trim());
      if (context.mounted) showMsg(context, 'Joined $name');
    } catch (e) {
      if (context.mounted) showMsg(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _join(context),
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.navyDark,
        icon: const Icon(Icons.group_add_rounded),
        label: const Text('Join class', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('enrollments').where('studentID', isEqualTo: Db.uid).snapshots(),
        builder: (context, eSnap) {
          final classes = eSnap.data?.docs.map((d) => d.data()).toList() ?? [];
          final ids = classes.map((c) => c['classID'] as String).take(30).toList();
          return ListView(padding: EdgeInsets.zero, children: [
            const _Header(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 90),
              child: Builder(builder: (context) {
                if (eSnap.hasError) return Center(child: Text('${eSnap.error}'));
                if (!eSnap.hasData) {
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
                            Text('${classes[i]['className'] ?? ''}',
                                style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary)),
                          ]),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 18),
                  const SectionTitle('Active attendance sessions', icon: Icons.sensors_rounded),
                  _Sessions(ids: ids),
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
  const _Header();

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    void openProfile() => Navigator.push(context, slideRoute(const ProfileScreen()));
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db.collection('users').doc(Db.uid).snapshots(),
      builder: (context, snap) {
        final name = (snap.data?.data()?['name'] ?? '') as String;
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
            IconButton(
              tooltip: 'Logout',
              icon: const Icon(Icons.logout_rounded, color: Colors.white),
              onPressed: () => FirebaseAuth.instance.signOut(),
            ),
          ],
          bottom: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db.collection('attendance_records').where('studentID', isEqualTo: Db.uid).snapshots(),
            builder: (context, rs) {
              final recs = rs.data?.docs.map((d) => d.data()).toList() ?? [];
              recs.sort((a, b) {
                final ta = a['timestamp'] as Timestamp?;
                final tb = b['timestamp'] as Timestamp?;
                if (ta == null || tb == null) return 0;
                return tb.compareTo(ta);
              });
              final present = recs.where((r) => r['status'] == 'present').length;
              var streak = 0;
              for (final r in recs) {
                if (r['status'] != 'present') break;
                streak++;
              }
              final rate = recs.isEmpty ? 0.0 : present / recs.length;
              return Container(
                padding: const EdgeInsets.all(14),
                decoration:
                    BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  RingProgress(
                    value: rate,
                    size: 72,
                    stroke: 8,
                    color: AppColors.accent,
                    track: Colors.white24,
                    child: AnimatedNumber(rate * 100,
                        suffix: '%', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('My attendance',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 2),
                      Text('Present in $present of ${recs.length} sessions',
                          style: TextStyle(color: Colors.white.withAlpha(215), fontSize: 13)),
                      const SizedBox(height: 6),
                      Row(children: [
                        const Icon(Icons.local_fire_department_rounded, size: 16, color: AppColors.accent),
                        const SizedBox(width: 4),
                        Text('$streak in a row', style: const TextStyle(color: Colors.white, fontSize: 12)),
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

class _Sessions extends StatelessWidget {
  final List<String> ids;
  const _Sessions({required this.ids});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('attendance_sessions').where('classID', whereIn: ids).snapshots(),
      builder: (context, sSnap) {
        if (!sSnap.hasData) {
          return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());
        }
        final now = DateTime.now();
        // Every enrolled student SEES the session, regardless of location (assignment rule).
        final active = sSnap.data!.docs.where((d) {
          final s = d.data();
          return s['status'] == 'active' && (s['expiryTime'] as Timestamp).toDate().isAfter(now);
        }).toList();
        if (active.isEmpty) {
          return const EmptyState(
            icon: Icons.wifi_tethering_off_rounded,
            title: 'No active sessions',
            subtitle: 'When your teacher starts attendance, it appears here instantly.',
          );
        }
        return Column(children: [
          for (int i = 0; i < active.length; i++) _tile(context, active[i], i),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              'You can see a session from anywhere, but you are only marked present when you are inside the allowed area.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
            ),
          ),
        ]);
      },
    );
  }

  Widget _tile(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> d, int i) {
    final s = d.data();
    final expiry = (s['expiryTime'] as Timestamp).toDate();
    final quiz = s['mode'] == 'quiz';
    return FadeSlideIn(
      index: i,
      child: AppCard(
        borderColor: AppColors.green.withAlpha(150),
        onTap: () => Navigator.push(
          context,
          slideRoute(quiz
              ? QuizScreen(sessionID: d.id, session: s)
              : PunchInScreen(sessionID: d.id, session: s)),
        ),
        child: Row(children: [
          IconBadge(icon: modeIcon('${s['mode']}'), color: AppColors.green),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const PulseDot(size: 7),
                Expanded(
                  child: Text('${s['className']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
              ]),
              Text('${modeLabel('${s['mode']}')} • radius ${s['radius']} m',
                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
              const SizedBox(height: 2),
              Text(quiz ? 'Tap to start the quiz' : 'Tap to punch in',
                  style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
          ),
          CountdownRing(expiry: expiry, size: 62, color: AppColors.green),
        ]),
      ),
    );
  }
}
