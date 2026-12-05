import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/db_service.dart';
import '../widgets/common.dart';
import '../widgets/ui.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _sid = TextEditingController();
  bool _login = true;
  bool _busy = false;
  bool _hidePass = true;
  String _role = 'student';

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      await Db.signInWithGoogle();
    } on FirebaseAuthException catch (e) {
      if (mounted && e.code != 'popup-closed-by-user' && e.code != 'cancelled-popup-request') {
        showMsg(context, '${e.code}: ${e.message}', error: true);
      }
    } catch (e) {
      if (mounted) showMsg(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      if (_login) {
        await FirebaseAuth.instance
            .signInWithEmailAndPassword(email: _email.text.trim(), password: _pass.text);
      } else {
        await Db.register(
          name: _name.text.trim(),
          email: _email.text.trim(),
          password: _pass.text,
          role: _role,
          studentID: _sid.text.trim(),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) showMsg(context, '${e.code}: ${e.message}', error: true);
    } catch (e) {
      if (mounted) showMsg(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  /// One-tap demo login: signs in, or creates the demo account the first time.
  Future<void> _demo(String role) async {
    setState(() => _busy = true);
    final email = 'demo_$role@classtrack.app';
    const pass = 'demo1234';
    try {
      try {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: pass);
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found' || e.code == 'invalid-credential') {
          await Db.register(
            name: role == 'teacher' ? 'Demo Teacher' : 'Demo Student',
            email: email,
            password: pass,
            role: role,
            studentID: role == 'student' ? '2026001' : '',
          );
        } else {
          rethrow;
        }
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) showMsg(context, '${e.code}: ${e.message}', error: true);
    } catch (e) {
      if (mounted) showMsg(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _hero() {
    return GradientHeader(
      child: Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 34),
        child: Column(children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, v, child) => Opacity(opacity: v, child: Transform.scale(scale: 0.9 + 0.1 * v, child: child)),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 8))],
              ),
              child: const NctLogo(height: 112, framed: false),
            ),
          ),
          const SizedBox(height: 18),
          const FadeSlideIn(
            index: 1,
            child: Text('ClassTrack',
                style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
          ),
          const SizedBox(height: 4),
          FadeSlideIn(
            index: 2,
            child: Text('Smart attendance, verified by location',
                style: TextStyle(color: Colors.white.withAlpha(215), fontSize: 14)),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(children: [
          _hero(),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Transform.translate(
                offset: const Offset(0, -24),
                child: FadeSlideIn(
                  index: 3,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: AppCard(
                      padding: const EdgeInsets.all(22),
                      child: Form(key: _form, child: _formBody()),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _formBody() {
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: Text(
          _login ? 'Welcome back' : 'Create your account',
          key: ValueKey(_login),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      const SizedBox(height: 4),
      Text(_login ? 'Sign in to continue' : 'Pick your role and fill in your details',
          style: TextStyle(color: Theme.of(context).hintColor)),
      const SizedBox(height: 18),
      AnimatedSize(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
        alignment: Alignment.topCenter,
        child: _login
            ? const SizedBox(width: double.infinity)
            : Column(children: [
                RoleSelector(value: _role, onChanged: (r) => setState(() => _role = r)),
                const SizedBox(height: 14),
                AppField(
                  controller: _name,
                  label: 'Full name',
                  icon: Icons.person_rounded,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your name' : null,
                ),
                const SizedBox(height: 14),
                if (_role == 'student') ...[
                  AppField(
                    controller: _sid,
                    label: 'Student ID',
                    icon: Icons.badge_rounded,
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your student ID' : null,
                  ),
                  const SizedBox(height: 14),
                ],
              ]),
      ),
      AppField(
        controller: _email,
        label: 'Email',
        icon: Icons.email_rounded,
        keyboardType: TextInputType.emailAddress,
        validator: (v) => (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
      ),
      const SizedBox(height: 14),
      AppField(
        controller: _pass,
        label: 'Password',
        icon: Icons.lock_rounded,
        obscure: _hidePass,
        suffix: IconButton(
          icon: Icon(_hidePass ? Icons.visibility_rounded : Icons.visibility_off_rounded),
          onPressed: () => setState(() => _hidePass = !_hidePass),
        ),
        validator: (v) => (v == null || v.length < 6) ? 'At least 6 characters' : null,
      ),
      const SizedBox(height: 20),
      GradientButton(
        label: _login ? 'LOGIN' : 'CREATE ACCOUNT',
        icon: _login ? Icons.login_rounded : Icons.person_add_alt_1_rounded,
        loading: _busy,
        onPressed: _submit,
      ),
      TextButton(
        onPressed: () => setState(() => _login = !_login),
        child: Text(_login ? "Don't have an account? Register" : 'Already have an account? Login'),
      ),
      Row(children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text('or', style: TextStyle(color: Theme.of(context).hintColor)),
        ),
        const Expanded(child: Divider()),
      ]),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: _busy ? null : _google,
        icon: const Icon(Icons.g_mobiledata_rounded, size: 30),
        label: const Text('Continue with Google'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      const SizedBox(height: 14),
      Text('Quick demo login',
          textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: _busy ? null : () => _demo('teacher'),
            icon: const Icon(Icons.co_present_rounded),
            label: const Text('Teacher'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: _busy ? null : () => _demo('student'),
            icon: const Icon(Icons.school_rounded),
            label: const Text('Student'),
          ),
        ),
      ]),
    ]);
  }
}
