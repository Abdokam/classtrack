import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/db_service.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';
import '../profile_screen.dart';
import 'class_screen.dart';

class TeacherHome extends StatelessWidget {
  const TeacherHome({super.key});

  Future<void> _createClass(BuildContext context) async {
    final res = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => const _CreateClassDialog(),
    );
    if (res == null) return;
    try {
      await Db.createClass(res['name']!, res['semester']!, res['code']!);
      if (context.mounted) showMsg(context, 'Class created');
    } catch (e) {
      if (context.mounted) showMsg(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createClass(context),
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.navyDark,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New class', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('classes').where('teacherID', isEqualTo: Db.uid).snapshots(),
        builder: (context, snap) {
          final docs = snap.data?.docs ?? [];
          final ids = docs.map((d) => d.id).take(30).toList();
          return ListView(padding: EdgeInsets.zero, children: [
            _Header(classCount: docs.length, classIDs: ids),
            if (snap.hasError)
              Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('${snap.error}')))
            else if (!snap.hasData)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else if (docs.isEmpty)
              const EmptyState(
                icon: Icons.class_rounded,
                title: 'No classes yet',
                subtitle: 'Tap "New class" to create your first class and get a join code.',
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 90),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SectionTitle('My classes', icon: Icons.class_rounded),
                  for (int i = 0; i < docs.length; i++)
                    FadeSlideIn(index: i, child: _ClassTile(id: docs[i].id, data: docs[i].data())),
                ]),
              ),
          ]);
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final int classCount;
  final List<String> classIDs;
  const _Header({required this.classCount, required this.classIDs});

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    void openProfile() => Navigator.push(context, slideRoute(const ProfileScreen()));
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db.collection('users').doc(Db.uid).snapshots(),
      builder: (context, snap) {
        final name = (snap.data?.data()?['name'] ?? '') as String;
        return HomeHeader(
          greeting: 'Welcome back,',
          name: name.isEmpty ? 'Teacher' : name,
          onProfile: openProfile,
          actions: [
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
          bottom: Row(children: [
            Expanded(child: _MiniStat(Icons.class_rounded, 'Classes', classCount)),
            const SizedBox(width: 10),
            Expanded(
              child: classIDs.isEmpty
                  ? const _MiniStat(Icons.groups_rounded, 'Students', 0)
                  : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: db.collection('enrollments').where('classID', whereIn: classIDs).snapshots(),
                      builder: (context, s) => _MiniStat(Icons.groups_rounded, 'Students', s.data?.docs.length ?? 0),
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: db.collection('attendance_sessions').where('teacherID', isEqualTo: Db.uid).snapshots(),
                builder: (context, s) =>
                    _MiniStat(Icons.event_available_rounded, 'Sessions', s.data?.docs.length ?? 0),
              ),
            ),
          ]),
        );
      },
    );
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final int value;
  const _MiniStat(this.icon, this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(16)),
      child: Column(children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(height: 4),
        AnimatedNumber(value,
            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
        Text(label, style: TextStyle(color: Colors.white.withAlpha(210), fontSize: 12)),
      ]),
    );
  }
}

class _ClassTile extends StatelessWidget {
  final String id;
  final Map<String, dynamic> data;
  const _ClassTile({required this.id, required this.data});

  @override
  Widget build(BuildContext context) {
    final sem = '${data['semester'] ?? ''}';
    return AppCard(
      onTap: () => Navigator.push(context, slideRoute(ClassScreen(classID: id, data: data))),
      child: Row(children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(gradient: AppColors.gradient, borderRadius: BorderRadius.circular(16)),
          child: const Icon(Icons.menu_book_rounded, color: Colors.white),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${data['name'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Wrap(spacing: 8, children: [
              if (sem.isNotEmpty) Text(sem, style: TextStyle(color: Theme.of(context).hintColor)),
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.vpn_key_rounded, size: 14, color: AppColors.primary),
                const SizedBox(width: 4),
                Text('${data['joinCode']}',
                    style: const TextStyle(
                        color: AppColors.primary, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
              ]),
            ]),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded),
      ]),
    );
  }
}

/// Create-class dialog: the teacher types the class ID (join code) himself.
class _CreateClassDialog extends StatefulWidget {
  const _CreateClassDialog();

  @override
  State<_CreateClassDialog> createState() => _CreateClassDialogState();
}

class _CreateClassDialogState extends State<_CreateClassDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _sem = TextEditingController();
  final _code = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('New class', style: TextStyle(fontWeight: FontWeight.w800)),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppField(
              controller: _name,
              label: 'Class name',
              icon: Icons.menu_book_rounded,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the class name' : null,
            ),
            const SizedBox(height: 12),
            AppField(controller: _sem, label: 'Semester (e.g. Fall 2026)', icon: Icons.calendar_month_rounded),
            const SizedBox(height: 12),
            AppField(
              controller: _code,
              label: 'Class ID',
              icon: Icons.vpn_key_rounded,
              helper: 'You choose it. 4 to 12 letters or numbers. Students use it to join.',
              capitalization: TextCapitalization.characters,
              style: const TextStyle(letterSpacing: 3, fontWeight: FontWeight.w800),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                LengthLimitingTextInputFormatter(12),
              ],
              validator: (v) => (v == null || v.trim().length < 4) ? 'At least 4 letters or numbers' : null,
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'semester': _sem.text.trim(),
              'code': _code.text.trim().toUpperCase(),
            });
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}
