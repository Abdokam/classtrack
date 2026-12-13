import 'package:flutter/material.dart';

import '../core/validators.dart';
import '../repositories/interfaces.dart';
import '../viewmodels/auth_view_model.dart';
import '../widgets/common.dart';
import '../widgets/ui.dart';

class AuthScreen extends StatefulWidget {
  final AuthViewModel? vm;
  const AuthScreen({super.key, this.vm});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late final AuthViewModel _vm = widget.vm ?? AuthViewModel(AppDeps.current.auth);
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _sid = TextEditingController();
  bool _login = true;
  bool _hidePass = true;
  String _role = 'student';

  @override
  void dispose() {
    if (widget.vm == null) _vm.dispose();
    super.dispose();
  }

  void _show(String? error) {
    if (error != null && mounted) showMsg(context, error, error: true);
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_login) {
      _show(await _vm.login(_email.text, _pass.text));
    } else {
      _show(await _vm.register(
        name: _name.text,
        email: _email.text,
        password: _pass.text,
        role: _role,
        studentID: _sid.text,
      ));
    }
  }

  /// Asks for the account email and sends a Firebase password-reset link.
  Future<void> _forgot() async {
    final ctrl = TextEditingController(text: _email.text.trim());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Reset password', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Enter your account email and we will send you a reset link.'),
          const SizedBox(height: 14),
          AppField(
            controller: ctrl,
            label: 'Email',
            icon: Icons.email_rounded,
            keyboardType: TextInputType.emailAddress,
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send link')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final err = await _vm.sendReset(ctrl.text);
    if (!mounted) return;
    if (err != null) {
      showMsg(context, err, error: true);
    } else {
      showMsg(context, 'If this email has an account, a reset link was sent to ${ctrl.text.trim()}');
    }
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
            builder: (context, v, child) =>
                Opacity(opacity: v, child: Transform.scale(scale: 0.9 + 0.1 * v, child: child)),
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
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => Scaffold(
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
      ),
    );
  }

  Widget _formBody() {
    final busy = _vm.busy;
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
                  validator: (v) => validateRequired(v, 'Enter your name'),
                ),
                const SizedBox(height: 14),
                if (_role == 'student') ...[
                  AppField(
                    controller: _sid,
                    label: 'Student ID',
                    icon: Icons.badge_rounded,
                    validator: (v) => validateRequired(v, 'Enter your student ID'),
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
        validator: validateEmail,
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
        validator: validatePassword,
      ),
      if (_login)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: busy ? null : _forgot,
            child: const Text('Forgot password?', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        )
      else
        const SizedBox(height: 14),
      GradientButton(
        label: _login ? 'LOGIN' : 'CREATE ACCOUNT',
        icon: _login ? Icons.login_rounded : Icons.person_add_alt_1_rounded,
        loading: busy,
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
        onPressed: busy ? null : () async => _show(await _vm.google()),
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
            onPressed: busy ? null : () async => _show(await _vm.demo('teacher')),
            icon: const Icon(Icons.co_present_rounded),
            label: const Text('Teacher'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: busy ? null : () async => _show(await _vm.demo('student')),
            icon: const Icon(Icons.school_rounded),
            label: const Text('Student'),
          ),
        ),
      ]),
    ]);
  }
}
