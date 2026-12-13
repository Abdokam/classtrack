import '../core/validators.dart';
import '../models/models.dart';
import '../repositories/interfaces.dart';
import 'base_view_model.dart';

/// Login, registration, Google sign-in, demo accounts, password reset, profile creation.
class AuthViewModel extends BaseViewModel {
  AuthViewModel(this._auth);
  final AuthRepository _auth;

  bool busy = false;
  late final Stream<AuthStatus> statusStream = _auth.watch().asBroadcastStream();

  /// Runs [action] with a busy flag. Returns null on success or the error text.
  Future<String?> _run(Future<void> Function() action) async {
    busy = true;
    update();
    try {
      await action();
      return null;
    } catch (e) {
      return errorText(e);
    } finally {
      busy = false;
      update();
    }
  }

  Future<String?> login(String email, String password) => _run(() => _auth.signIn(email.trim(), password));

  Future<String?> register({
    required String name,
    required String email,
    required String password,
    required String role,
    String studentID = '',
  }) =>
      _run(() => _auth.register(
            name: name.trim(),
            email: email.trim(),
            password: password,
            role: role,
            studentID: studentID.trim(),
          ));

  Future<void> signOut() => _auth.signOut();

  Future<String?> google() => _run(_auth.signInWithGoogle);

  Future<String?> createProfile({required String name, required String role, String studentID = ''}) =>
      _run(() => _auth.createProfile(name: name.trim(), role: role, studentID: studentID.trim()));

  /// One-tap demo account: sign in, or create it the first time.
  Future<String?> demo(String role) {
    final email = 'demo_$role@classtrack.app';
    const pass = 'demo1234';
    return _run(() async {
      try {
        await _auth.signIn(email, pass);
      } on AppException catch (first) {
        try {
          await _auth.register(
            name: role == 'teacher' ? 'Demo Teacher' : 'Demo Student',
            email: email,
            password: pass,
            role: role,
            studentID: role == 'student' ? '2026001' : '',
          );
        } on AppException {
          throw first;
        }
      }
    });
  }

  /// Returns null when the reset link was requested, otherwise an error text.
  Future<String?> sendReset(String email) async {
    final bad = validateEmail(email);
    if (bad != null) return bad;
    return _run(() => _auth.sendPasswordReset(email.trim()));
  }
}
