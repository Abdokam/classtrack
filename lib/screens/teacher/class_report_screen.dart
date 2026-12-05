import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/db_service.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';

/// Basic report for one class: per-student present / rejected / absent counts and attendance %.
class ClassReportScreen extends StatelessWidget {
  final String classID;
  final String className;
  const ClassReportScreen({super.key, required this.classID, required this.className});

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('enrollments').where('classID', isEqualTo: classID).snapshots(),
      builder: (context, eSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('attendance_sessions').where('classID', isEqualTo: classID).snapshots(),
        builder: (context, sSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: db
              .collection('attendance_records')
              .where('classID', isEqualTo: classID)
              .where('teacherID', isEqualTo: Db.uid)
              .snapshots(),
          builder: (context, rSnap) {
            final err = eSnap.error ?? sSnap.error ?? rSnap.error;
            if (err != null) {
              return Scaffold(appBar: gradientAppBar('Report'), body: Center(child: Text('$err')));
            }
            if (!eSnap.hasData || !sSnap.hasData || !rSnap.hasData) {
              return Scaffold(
                appBar: gradientAppBar('Report'),
                body: const Center(child: CircularProgressIndicator()),
              );
            }
            final now = DateTime.now();
            final finished = sSnap.data!.docs
                .where((d) => now.isAfter((d['expiryTime'] as Timestamp).toDate()))
                .map((d) => d.id)
                .toSet();
            final total = finished.length;
            final recs = rSnap.data!.docs.map((d) => d.data()).where((r) => finished.contains(r['sessionID'])).toList();

            final rows = eSnap.data!.docs.map((d) {
              final st = d.data();
              final mine = recs.where((r) => r['studentID'] == st['studentID']);
              final present = mine.where((r) => r['status'] == 'present').length;
              final rejected = mine.where((r) => r['status'] == 'rejected').length;
              final absent = total - present - rejected < 0 ? 0 : total - present - rejected;
              final pct = total == 0 ? 0 : (present * 100 / total).round();
              return <String, dynamic>{
                'name': st['studentName'] ?? '',
                'uid': st['universityID'] ?? '',
                'present': present,
                'rejected': rejected,
                'absent': absent,
                'pct': pct,
              };
            }).toList()
              ..sort((a, b) => (b['pct'] as int).compareTo(a['pct'] as int));

            final avg = rows.isEmpty ? 0 : (rows.fold<int>(0, (n, r) => n + (r['pct'] as int)) / rows.length).round();

            String csv() {
              final b = StringBuffer('Name,University ID,Present,Rejected,Absent,Attendance %\n');
              for (final r in rows) {
                b.writeln('"${r['name']}",${r['uid']},${r['present']},${r['rejected']},${r['absent']},${r['pct']}');
              }
              return b.toString();
            }

            return Scaffold(
              appBar: gradientAppBar('Report • $className', actions: [
                IconButton(
                  tooltip: 'Copy as CSV',
                  icon: const Icon(Icons.copy_all_rounded),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: csv()));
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
                          const Text('Class average', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          const SizedBox(height: 6),
                          Text('Finished sessions: $total', style: TextStyle(color: Theme.of(context).hintColor)),
                          Text('Students: ${rows.length}', style: TextStyle(color: Theme.of(context).hintColor)),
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
                for (int i = 0; i < rows.length; i++)
                  FadeSlideIn(index: i, child: _row(context, rows[i])),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _row(BuildContext context, Map<String, dynamic> r) {
    final pct = r['pct'] as int;
    final color = pct >= 75 ? AppColors.green : (pct >= 50 ? AppColors.orange : AppColors.red);
    return AppCard(
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(children: [
        Row(children: [
          CircleAvatar(
            backgroundColor: color.withAlpha(36),
            child: Text(('${r['name']}').isEmpty ? '?' : '${r['name']}'[0].toUpperCase(),
                style: TextStyle(color: color, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w700))),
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
          Text('Present ${r['present']}', style: const TextStyle(color: AppColors.green, fontSize: 12)),
          Text('Rejected ${r['rejected']}', style: const TextStyle(color: AppColors.red, fontSize: 12)),
          Text('Absent ${r['absent']}', style: const TextStyle(color: AppColors.orange, fontSize: 12)),
        ]),
      ]),
    );
  }
}
