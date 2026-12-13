/// Input validation shared by the forms (and unit-tested).

String? validateEmail(String? v) =>
    (v == null || !v.contains('@') || v.trim().length < 5) ? 'Enter a valid email' : null;

String? validatePassword(String? v) => (v == null || v.length < 6) ? 'At least 6 characters' : null;

String? validateRequired(String? v, String message) =>
    (v == null || v.trim().isEmpty) ? message : null;

/// Class IDs (join codes) are chosen by the teacher: 4 to 12 letters or numbers.
String? validateClassId(String? v) {
  final t = (v ?? '').trim();
  return RegExp(r'^[A-Za-z0-9]{4,12}$').hasMatch(t) ? null : '4 to 12 letters or numbers';
}
