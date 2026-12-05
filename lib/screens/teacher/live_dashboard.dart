import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/db_service.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';

/// Real-time view of a session: who is present / rejected / absent / still waiting.
class LiveDashboard extends StatefulWidget {
  final String sessionID;
  const LiveDashboard({super.key, required this.sessionID});

  @override
  State<LiveDashboard> createState() => _LiveDashboardState();
}

class _LiveDashboardState extends State<LiveDashboard> {
  bool _closing = false;
  String _filter = 'all';

  /// After expiry, the backend marks everyone without a record as absent.
  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    try {
      await Db.closeSession(widget.sessionID);
    } catch (e) {
      _closing = false;
      if (mounted) showMsg(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db.collection('attendance_sessions').doc(widget.sessionID).snapshots(),
      builder: (context, sSnap) {
        if (!sSnap.hasData || !sSnap.data!.exists) {
          return Scaffold(
            appBar: gradientAppBar('Session'),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final s = sSnap.data!.data()!;
        final expiry = (s['expiryTime'] as Timestamp).toDate();
        final expired = DateTime.now().isAfter(expiry);
        final closed = s['status'] == 'closed';

        if (expired && !closed) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _close());
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: db.collection('enrollments').where('classID', isEqualTo: s['classID']).snapshots(),
          builder: (context, eSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db
                .collection('attendance_records')
                .where('sessionID', isEqualTo: widget.sessionID)
                .where('teacherID', isEqualTo: Db.uid)
                .snapshots(),
            builder: (context, rSnap) {
              final err = eSnap.error ?? rSnap.error;
              if (err != null) {
                return Scaffold(appBar: gradientAppBar('Session'), body: Center(child: Text('$err')));
              }
              if (!eSnap.hasData || !rSnap.hasData) {
                return Scaffold(
                  appBar: gradientAppBar('Session'),
                  body: const Center(child: CircularProgressIndicator()),
                );
              }
              final records = {for (final d in rSnap.data!.docs) d.data()['studentID']: d.data()};
              final students = eSnap.data!.docs.map((d) => d.data()).toList();

              String statusOf(Map<String, dynamic> st) =>
                  records[st['studentID']]?['status'] ?? (expired ? 'absent' : 'waiting');

              int count(String k) => students.where((st) => statusOf(st) == k).length;
              final present = count('present');
              final rejected = count('rejected');
              final absent = count('absent');
              final waiting = count('waiting');
              final total = students.length;
              final isQuiz = s['mode'] == 'quiz';

              final visible = students.where((st) => _filter == 'all' || statusOf(st) == _filter).toList();

              // Quiz leaderboard: best score first, then fastest submission.
              final board = <Map<String, dynamic>>[];
              if (isQuiz) {
                for (final st in students) {
                  final r = records[st['studentID']];
                  if (r != null && r['status'] == 'present' && r['quizScore'] != null) {
                    board.add({'name': st['studentName'] ?? '', 'score': r['quizScore'], 'ts': r['timestamp']});
                  }
                }
                board.sort((a, b) {
                  final byScore = (b['score'] as num).compareTo(a['score'] as num);
                  if (byScore != 0) return byScore;
                  final ta = a['ts'] as Timestamp?;
                  final tb = b['ts'] as Timestamp?;
                  if (ta == null || tb == null) return 0;
                  return ta.compareTo(tb);
                });
              }

              String csv() {
                final b = StringBuffer('Name,University ID,Status,Distance (m),Quiz score\n');
                for (final st in students) {
                  final r = records[st['studentID']];
                  b.writeln('"${st['studentName'] ?? ''}",${st['universityID'] ?? ''},${statusOf(st)},'
                      '${r?['distance'] ?? ''},${r?['quizScore'] ?? ''}');
                }
                return b.toString();
              }

              return Scaffold(
                appBar: gradientAppBar('${s['className']} • ${modeLabel('${s['mode']}')}', actions: [
                  IconButton(
                    tooltip: 'Copy results as CSV',
                    icon: const Icon(Icons.copy_all_rounded),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: csv()));
                      showMsg(context, 'Results copied as CSV');
                    },
                  ),
                ]),
                body: ListView(padding: const EdgeInsets.all(16), children: [
                  _topCard(context, s, expiry, expired, closed),
                  const SizedBox(height: 14),
                  FadeSlideIn(
                    index: 1,
                    child: Row(children: [
                      Expanded(child: _StatTile('Present', present, Icons.check_circle_rounded, AppColors.green)),
                      const SizedBox(width: 8),
                      Expanded(child: _StatTile('Rejected', rejected, Icons.cancel_rounded, AppColors.red)),
                      const SizedBox(width: 8),
                      Expanded(child: _StatTile('Absent', absent, Icons.remove_circle_rounded, AppColors.orange)),
                      const SizedBox(width: 8),
                      Expanded(child: _StatTile('Waiting', waiting, Icons.hourglass_top_rounded, Colors.blueGrey)),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  FadeSlideIn(
                    index: 2,
                    child: AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Text('Attendance rate', style: TextStyle(fontWeight: FontWeight.w800)),
                          const Spacer(),
                          AnimatedNumber(total == 0 ? 0 : present * 100 / total,
                              suffix: '%',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 18, color: AppColors.green)),
                        ]),
                        const SizedBox(height: 10),
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: total == 0 ? 0 : present / total),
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
                        Text('$present of $total students present',
                            style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                      ]),
                    ),
                  ),
                  if (board.isNotEmpty) ...[
                    const SectionTitle('Quiz leaderboard', icon: Icons.emoji_events_rounded),
                    for (int i = 0; i < board.length && i < 3; i++)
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
                              child: Text('${board[i]['name']}',
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            Text('${board[i]['score']}/5',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: 18, color: AppColors.primary)),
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
                            label: Text(f[0].toUpperCase() + f.substring(1)),
                            selected: _filter == f,
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  if (students.isEmpty)
                    const EmptyState(
                      icon: Icons.group_off_rounded,
                      title: 'No students enrolled',
                      subtitle: 'Students appear here after joining with the class code.',
                    )
                  else if (visible.isEmpty)
                    const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nobody in this filter')))
                  else
                    for (int i = 0; i < visible.length; i++) _studentTile(context, visible[i], records, statusOf(visible[i]), isQuiz, i),
                  const SizedBox(height: 24),
                ]),
              );
            },
          ),
        );
      },
    );
  }

  Widget _topCard(BuildContext context, Map<String, dynamic> s, DateTime expiry, bool expired, bool closed) {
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
              expiry: expiry,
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
                Text(!expired ? 'Session live' : (closed ? 'Session closed' : 'Closing...'),
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 8),
              _info(Icons.radar_rounded, 'Radius ${s['radius']} m'),
              const SizedBox(height: 4),
              _info(modeIcon('${s['mode']}'), modeLabel('${s['mode']}')),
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

  Widget _studentTile(BuildContext context, Map<String, dynamic> st, Map<dynamic, Map<String, dynamic>> records,
      String status, bool isQuiz, int i) {
    final rec = records[st['studentID']];
    final parts = <String>[
      if (rec?['distance'] != null) '${rec!['distance']} m',
      if (isQuiz && rec?['quizScore'] != null) 'Score ${rec!['quizScore']}/5',
      if (rec?['mocked'] == true) 'Fake GPS detected',
    ];
    final name = '${st['studentName'] ?? ''}';
    return FadeSlideIn(
      index: i,
      child: AppCard(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          CircleAvatar(
            backgroundColor: statusColorOf(status).withAlpha(40),
            child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                style: TextStyle(color: statusColorOf(status), fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (parts.isNotEmpty)
                Text(parts.join(' • '), style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
            ]),
          ),
          StatusChip(status),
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
        Text(label, style: const TextStyle(fontSize: 11)),
      ]),
    );
  }
}
