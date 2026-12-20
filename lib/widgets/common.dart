import 'dart:async';

import 'package:flutter/material.dart';

import '../app_settings.dart';
import 'ui.dart';

void showMsg(BuildContext context, String msg, {bool error = false}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    backgroundColor: error ? AppColors.red : const Color(0xFF1F2A44),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    content: Row(children: [
      Icon(error ? Icons.error_outline : Icons.info_outline, color: Colors.white, size: 20),
      const SizedBox(width: 10),
      Expanded(child: Text(AppSettings.text(msg), style: const TextStyle(color: Colors.white))),
    ]),
  ));
}

String modeLabel(String mode) => mode == 'quiz' ? 'Quiz' : 'Punch-In';

IconData modeIcon(String mode) => mode == 'quiz' ? Icons.quiz_rounded : Icons.touch_app_rounded;

Color statusColor(String s) => statusColorOf(s);

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String fmtDateTime(DateTime d) {
  final h = d.hour.toString().padLeft(2, '0');
  final m = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${_months[d.month - 1]}, $h:$m';
}

/// Countdown to [expiry] shown as mm:ss. Calls [onDone] once when it reaches zero.
class Countdown extends StatefulWidget {
  final DateTime expiry;
  final VoidCallback? onDone;
  final TextStyle? style;
  const Countdown({super.key, required this.expiry, this.onDone, this.style});

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;
  Duration _left = Duration.zero;
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(_tick);
    });
  }

  void _tick() {
    final left = widget.expiry.difference(DateTime.now());
    if (left.isNegative || left == Duration.zero) {
      _left = Duration.zero;
      _timer?.cancel();
      if (!_fired) {
        _fired = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onDone?.call();
        });
      }
    } else {
      _left = left;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _left.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = _left.inSeconds.remainder(60).toString().padLeft(2, '0');
    return Text('$m:$s', style: widget.style ?? Theme.of(context).textTheme.headlineMedium);
  }
}
