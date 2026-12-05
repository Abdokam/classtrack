import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/db_service.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';

/// The student's own attendance history (read-only; records are written by the backend).
class StudentHistoryScreen extends StatelessWidget {
  const StudentHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: gradientAppBar('My attendance history'),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('attendance_records')
            .where('studentID', isEqualTo: Db.uid)
            .snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs.map((d) => d.data()).toList()
            ..sort((a, b) {
              final ta = a['timestamp'] as Timestamp?;
              final tb = b['timestamp'] as Timestamp?;
              if (ta == null || tb == null) return 0;
              return tb.compareTo(ta);
            });
          if (docs.isEmpty) {
            return const EmptyState(
              icon: Icons.history_toggle_off_rounded,
              title: 'No records yet',
              subtitle: 'Your attendance will show up here after your first session.',
            );
          }
          final present = docs.where((r) => r['status'] == 'present').length;
          final rate = present / docs.length;
          return ListView(padding: const EdgeInsets.all(16), children: [
            FadeSlideIn(
              child: AppCard(
                child: Row(children: [
                  RingProgress(
                    value: rate,
                    size: 84,
                    color: rate >= 0.75 ? AppColors.green : AppColors.orange,
                    child: AnimatedNumber(rate * 100,
                        suffix: '%', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Overall attendance', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text('Present in $present of ${docs.length} sessions',
                          style: TextStyle(color: Theme.of(context).hintColor)),
                    ]),
                  ),
                ]),
              ),
            ),
            const SectionTitle('Sessions', icon: Icons.event_note_rounded),
            for (int i = 0; i < docs.length; i++) FadeSlideIn(index: i, child: _tile(context, docs[i])),
          ]);
        },
      ),
    );
  }

  Widget _tile(BuildContext context, Map<String, dynamic> r) {
    final status = '${r['status']}';
    final ts = (r['timestamp'] as Timestamp?)?.toDate();
    final parts = <String>[
      modeLabel('${r['mode'] ?? 'punch_in'}'),
      if (ts != null) fmtDateTime(ts),
      if (r['distance'] != null) '${r['distance']} m',
      if (r['quizScore'] != null) 'Score ${r['quizScore']}/5',
    ];
    return AppCard(
      margin: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        IconBadge(icon: statusIconOf(status), color: statusColorOf(status), size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r['className'] ?? 'Class'}', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(parts.join(' • '), style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
          ]),
        ),
        StatusChip(status),
      ]),
    );
  }
}
