import 'package:flutter/material.dart';
import '../../app_settings.dart';
import 'package:flutter/services.dart';

import '../../core/validators.dart';
import '../../models/models.dart';
import '../../repositories/interfaces.dart';
import '../../viewmodels/teacher_view_models.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';
import '../profile_screen.dart';
import 'class_screen.dart';
import 'class_report_screen.dart';

class TeacherHome extends StatefulWidget {
  final TeacherHomeViewModel? vm;
  const TeacherHome({super.key, this.vm});

  @override
  State<TeacherHome> createState() => _TeacherHomeState();
}

class _TeacherHomeState extends State<TeacherHome> {
  late final TeacherHomeViewModel _vm = widget.vm ?? _make();
  int _navIndex = 0;

  TeacherHomeViewModel _make() {
    final d = AppDeps.current;
    return TeacherHomeViewModel(d.classes, d.sessions, d.auth);
  }

  @override
  void dispose() {
    if (widget.vm == null) _vm.dispose();
    super.dispose();
  }

  Future<void> _createClass() async {
    final res = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => const _CreateClassDialog(),
    );
    if (res == null) return;
    final err = await _vm.createClass(res['name']!, res['semester']!, res['code']!);
    if (!mounted) return;
    showMsg(context, err ?? 'Class created', error: err != null);
  }

  Future<void> _openAttendance() async {
    final classes = await _vm.classes.first;
    if (!mounted) return;
    if (classes.isEmpty) {
      showMsg(context, AppSettings.text('Create a class first'));
      return;
    }
    final selected = await showModalBottomSheet<ClassInfo>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Text(AppSettings.text('Choose a class'),
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ),
            for (final info in classes)
              ListTile(
                leading: const Icon(Icons.fact_check_rounded, color: AppColors.primary),
                title: Text(info.name),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(ctx, info),
              ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    Navigator.push(context, slideRoute(ClassReportScreen(classID: selected.id, className: selected.name)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: NavigationBar(
        selectedIndex: _navIndex,
        backgroundColor: Theme.of(context).cardColor,
        indicatorColor: AppColors.accent.withAlpha(48),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_rounded),
            label: AppSettings.text('Home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.add_circle_rounded),
            label: AppSettings.text('New Class'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.fact_check_rounded),
            label: AppSettings.text('Attendance'),
          ),
        ],
        onDestinationSelected: (index) {
          setState(() => _navIndex = index);
          if (index == 1) _createClass();
          if (index == 2) _openAttendance();
        },
      ),
      body: StreamBuilder<List<ClassInfo>>(
        stream: _vm.classes,
        builder: (context, snap) {
          final list = snap.data ?? [];
          final ids = list.map((c) => c.id).toList();
          return ListView(padding: EdgeInsets.zero, children: [
            _Header(vm: _vm, classCount: list.length, classIDs: ids),
            if (snap.hasError)
              Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('${snap.error}')))
            else if (!snap.hasData)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else if (list.isEmpty)
              const EmptyState(
                icon: Icons.class_rounded,
                title: 'No classes yet',
                subtitle: 'Tap "New class" to create your first class and choose its class ID.',
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 90),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SectionTitle('My classes', icon: Icons.class_rounded),
                  for (int i = 0; i < list.length; i++) FadeSlideIn(index: i, child: _ClassTile(info: list[i])),
                ]),
              ),
          ]);
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final TeacherHomeViewModel vm;
  final int classCount;
  final List<String> classIDs;
  const _Header({required this.vm, required this.classCount, required this.classIDs});

  @override
  Widget build(BuildContext context) {
    void openProfile() => Navigator.push(context, slideRoute(const ProfileScreen()));
    return StreamBuilder<AppUser?>(
      stream: vm.user,
      builder: (context, snap) {
        final name = snap.data?.name ?? '';
        return HomeHeader(
          greeting: 'Welcome back,',
          name: name.isEmpty ? 'Teacher' : name,
          onProfile: openProfile,
          actions: [
            IconButton(
              tooltip: AppSettings.text('Profile'),
              icon: const Icon(Icons.person_rounded, color: Colors.white),
              onPressed: openProfile,
            ),
            IconButton(
              tooltip: AppSettings.text('Logout'),
              icon: const Icon(Icons.logout_rounded, color: Colors.white),
              onPressed: vm.signOut,
            ),
          ],
          bottom: Row(children: [
            Expanded(child: _MiniStat(Icons.class_rounded, 'Classes', classCount)),
            const SizedBox(width: 10),
            Expanded(
              child: StreamBuilder<List<Enrollment>>(
                stream: vm.studentsOf(classIDs),
                builder: (context, s) => _MiniStat(Icons.groups_rounded, 'Students', s.data?.length ?? 0),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StreamBuilder<List<SessionInfo>>(
                stream: vm.sessions,
                builder: (context, s) => _MiniStat(Icons.event_available_rounded, 'Sessions', s.data?.length ?? 0),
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
        AnimatedNumber(value, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
        Text(AppSettings.text(label), style: TextStyle(color: Colors.white.withAlpha(210), fontSize: 12)),
      ]),
    );
  }
}

class _ClassTile extends StatelessWidget {
  final ClassInfo info;
  const _ClassTile({required this.info});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => Navigator.push(context, slideRoute(ClassScreen(info: info))),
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
            Text(info.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Wrap(spacing: 8, children: [
              if (info.semester.isNotEmpty) Text(info.semester, style: TextStyle(color: Theme.of(context).hintColor)),
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.vpn_key_rounded, size: 14, color: AppColors.primary),
                const SizedBox(width: 4),
                Text(info.joinCode,
                    style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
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
      title: Text(AppSettings.text('New class'), style: TextStyle(fontWeight: FontWeight.w800)),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppField(
              controller: _name,
              label: 'Class name',
              icon: Icons.menu_book_rounded,
              validator: (v) => validateRequired(v, 'Enter the class name'),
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
              validator: validateClassId,
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(AppSettings.text('Cancel'))),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'semester': _sem.text.trim(),
              'code': _code.text.trim().toUpperCase(),
            });
          },
          child: Text(AppSettings.text('Create')),
        ),
      ],
    );
  }
}
