import 'package:flutter/foundation.dart';

import '../models/models.dart';

/// Base class: safe notifyListeners (never after dispose) and readable error text.
abstract class BaseViewModel extends ChangeNotifier {
  bool _disposed = false;
  bool get isDisposed => _disposed;

  void update() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

String errorText(Object e) => e is AppException ? e.message : '$e';
