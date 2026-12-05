import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/db_service.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';
import 'class_report_screen.dart';
import 'live_dashboard.dart';
import 'start_session_screen.dart';

class ClassScreen extends StatefulWidget {
  final String classID;
  final Map<String, dynamic> data;
  const ClassScreen({super.key, required this.classID, required this.data});

  @override
  State<ClassScreen> createState() => _ClassScreenState();
}

class _ClassScreenState extends State<ClassScreen> {
  final _closing = <String>{};

  String get classID => widget.classID;
  Map<String, dynamic> get data => widget.data;

  /// Expired sessions that are still "active" get closed by the backend,
  /// which marks every student without a record as absent.
  void _autoClose(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    final now = DateTime.now();
    for (final d in docs) {
      final s = d.data();
      final expired = now.isAfter((s['expiryTime'] as Timestamp).toDate());
      if (s['status'] == 'active' && expired && _closing.add(d.id)) {
        Db.closeSession(d.id).catchError((_) {
          _closing.remove(d.id);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    final name = '${data['name'] ?? 'Class'}';
    final code = '${data['joinCode'] ?? ''}';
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
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              ),
            ]),
            if ('${data['semester'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text('${data['semester']}', style: TextStyle(color: Colors.white.withAlpha(210))),
              ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
              decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('CLASS ID', style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 11, letterSpacing: 1.5)),
                    const SizedBox(height: 2),
                    Text(code,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 6)),
                  ]),
                ),
                IconButton(
                  tooltip: 'Copy class ID',
                  icon: const Icon(Icons.copy_rounded, color: Colors.white),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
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
                    context, slideRoute(StartSessionScreen(classID: classID, className: name))),
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 1,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.bar_chart_rounded),
                label: const Text('Attendance report'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: () => Navigator.push(
                    context, slideRoute(ClassReportScreen(classID: classID, className: name))),
              ),
            ),
            const SizedBox(height: 18),
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db.collection('enrollments').where('classID', isEqualTo: classID).snapshots(),
              builder: (context, snap) {
                final docs = snap.data?.docs ?? [];
                return FadeSlideIn(
                  index: 2,
                  child: AppCard(
                    padding: EdgeInsets.zero,
                    child: Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        leading: const IconBadge(icon: Icons.groups_rounded, size: 40),
                        title: Text('Enrolled students: ${docs.length}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        children: docs.isEmpty
                            ? [
                                const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Text('Nobody joined yet. Share the class ID with your students.'),
                                )
                              ]
                            : docs
                                .map((d) => ListTile(
                                      dense: true,
                                      leading: CircleAvatar(
                                        radius: 16,
                                        backgroundColor: AppColors.primary.withAlpha(30),
                                        child: Text(
                                          ('${d.data()['studentName'] ?? '?'}').isEmpty
                                              ? '?'
                                              : '${d.data()['studentName']}'[0].toUpperCase(),
                                          style: const TextStyle(
                                              color: AppColors.primary, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                      title: Text('${d.data()['studentName'] ?? ''}'),
                                      subtitle: Text('ID: ${d.data()['universityID'] ?? ''}'),
                                    ))
                                .toList(),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SectionTitle('Session history', icon: Icons.history_rounded),
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db.collection('attendance_sessions').where('classID', isEqualTo: classID).snapshots(),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());
                }
                final docs = snap.data!.docs.toList()
                  ..sort((a, b) => (b['startTime'] as Timestamp).compareTo(a['startTime'] as Timestamp));
                _autoClose(docs);
                if (docs.isEmpty) {
                  return const EmptyState(
                    icon: Icons.event_busy_rounded,
                    title: 'No sessions yet',
                    subtitle: 'Start your first attendance session above.',
                  );
                }
                return Column(children: [
                  for (int i = 0; i < docs.length; i++) _sessionTile(context, docs[i], i),
                ]);
              },
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _sessionTile(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> d, int i) {
    final s = d.data();
    final start = (s['startTime'] as Timestamp).toDate();
    final live = DateTime.now().isBefore((s['expiryTime'] as Timestamp).toDate());
    return FadeSlideIn(
      index: i,
      child: AppCard(
        onTap: () => Navigator.push(context, slideRoute(LiveDashboard(sessionID: d.id))),
        child: Row(children: [
          IconBadge(icon: modeIcon('${s['mode']}'), color: live ? AppColors.green : AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${modeLabel('${s['mode']}')} • ${fmtDateTime(start)}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('Radius ${s['radius']} m', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
            ]),
          ),
          if (live) ...[
            const PulseDot(size: 8),
            const Text('Live', style: TextStyle(color: AppColors.green, fontWeight: FontWeight.w800)),
          ] else
            Text('Closed', style: TextStyle(color: Theme.of(context).hintColor)),
          const Icon(Icons.chevron_right_rounded),
        ]),
      ),
    );
  }
}
