import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/db_service.dart';
import '../widgets/common.dart';
import '../widgets/ui.dart';

/// Shown once after the first Google sign-in so the user can pick a role.
class RoleSetupScreen extends StatefulWidget {
  final User user;
  const RoleSetupScreen({super.key, required this.user});

  @override
  State<RoleSetupScreen> createState() => _RoleSetupScreenState();
}

class _RoleSetupScreenState extends State<RoleSetupScreen> {
  late final TextEditingController _name = TextEditingController(text: widget.user.displayName ?? '');
  final _sid = TextEditingController();
  String _role = 'student';
  bool _busy = false;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return showMsg(context, 'Enter your name', error: true);
    if (_role == 'student' && _sid.text.trim().isEmpty) {
      return showMsg(context, 'Enter your student ID', error: true);
    }
    setState(() => _busy = true);
    try {
      await Db.createProfile(name: _name.text.trim(), role: _role, studentID: _sid.text.trim());
    } catch (e) {
      if (mounted) {
        showMsg(context, '$e', error: true);
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: gradientAppBar('Complete your profile', actions: [
        IconButton(icon: const Icon(Icons.logout_rounded), onPressed: () => FirebaseAuth.instance.signOut()),
      ]),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: FadeSlideIn(
              child: AppCard(
                padding: const EdgeInsets.all(22),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(widget.user.email ?? '',
                      textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
                  const SizedBox(height: 16),
                  RoleSelector(value: _role, onChanged: (r) => setState(() => _role = r)),
                  const SizedBox(height: 14),
                  AppField(controller: _name, label: 'Full name', icon: Icons.person_rounded),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 250),
                    child: _role == 'student'
                        ? Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: AppField(controller: _sid, label: 'Student ID', icon: Icons.badge_rounded),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  const SizedBox(height: 20),
                  GradientButton(label: 'CONTINUE', icon: Icons.arrow_forward_rounded, loading: _busy, onPressed: _save),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
