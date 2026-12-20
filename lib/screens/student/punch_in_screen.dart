import 'package:flutter/material.dart';
import '../../app_settings.dart';

import '../../models/models.dart';
import '../../repositories/interfaces.dart';
import '../../viewmodels/student_view_models.dart';
import '../../widgets/ui.dart';
import 'student_result.dart';

/// View of the PUNCH IN screen. All logic lives in [PunchInViewModel].
class PunchInScreen extends StatefulWidget {
  final SessionInfo session;
  final PunchInViewModel? vm;
  const PunchInScreen({super.key, required this.session, this.vm});

  @override
  State<PunchInScreen> createState() => _PunchInScreenState();
}

class _PunchInScreenState extends State<PunchInScreen> {
  late final PunchInViewModel _vm = widget.vm ?? _make();

  PunchInViewModel _make() {
    final d = AppDeps.current;
    return PunchInViewModel(d.attendance, d.location, widget.session);
  }

  @override
  void initState() {
    super.initState();
    _vm.refreshLocation(); // permission + current position + distance to the teacher (FR4)
  }

  @override
  void dispose() {
    if (widget.vm == null) _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Scaffold(
      appBar: gradientAppBar(s.className),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: StreamBuilder<AttendanceRecord?>(
              stream: _vm.myRecord,
              builder: (context, snap) => ListenableBuilder(
                listenable: _vm,
                builder: (context, _) => _content(context, snap.data),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, AttendanceRecord? rec) {
    final s = widget.session;
    final done = (rec != null && rec.status == 'present') || _vm.status == PunchStatus.accepted;
    final AttendanceResult? result = (rec != null && rec.status == 'present' && _vm.result == null)
        ? AttendanceResult(
            accepted: true,
            reason: 'accepted',
            message: 'Your attendance is recorded',
            distance: rec.distance,
          )
        : _vm.result;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      FadeSlideIn(
        child: Text(
          AppSettings.text(done ? 'All set!' : (_vm.expired ? 'Session ended' : 'Tap to punch in')),
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
        ),
      ),
      const SizedBox(height: 6),
      Text('${AppSettings.text('Allowed radius:')} ${s.radius.round()} m', style: TextStyle(color: Theme.of(context).hintColor)),
      const SizedBox(height: 14),
      _distanceChip(context),
      const SizedBox(height: 18),
      if (!done)
        ShakeWidget(
          trigger: _vm.shakeCount,
          child: CountdownRing(
            expiry: s.expiryTime,
            size: 250,
            color: AppColors.primary,
            onDone: _vm.markExpired,
            center: _PunchButton(
              status: _vm.status,
              enabled: !_vm.expired,
              onTap: _vm.punch,
            ),
          ),
        )
      else
        const SizedBox(height: 8),
      const SizedBox(height: 22),
      if (result != null) ResultCard(result: result),
      if (result == null && _vm.error != null)
        Text(AppSettings.text(_vm.error!), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.red)),
      if (result == null && _vm.error == null && !_vm.expired)
        Text(
          AppSettings.text('Your location is verified on the server.\nMake sure GPS is on and you are inside the classroom.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13),
        ),
      if (_vm.expired && result == null)
        Text(AppSettings.text('This session has expired.'), style: TextStyle(color: AppColors.red)),
      if (result != null) ...[
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back_rounded),
          label: Text(AppSettings.text('Back to home')),
        ),
      ],
    ]);
  }

  /// Distance to the teacher, shown before the student taps PUNCH IN.
  Widget _distanceChip(BuildContext context) {
    final d = _vm.distance;
    final inside = _vm.insideArea;
    final color = d == null ? Colors.blueGrey : (inside ? AppColors.green : AppColors.red);
    final accuracy = _vm.fix?.accuracy ?? 0;
    // Implicit animation: the chip fades in when the first position arrives.
    return AnimatedOpacity(
      opacity: d == null && !_vm.busy ? 0.5 : 1,
      duration: const Duration(milliseconds: 300),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: color.withAlpha(30), borderRadius: BorderRadius.circular(16)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(
              d == null
                  ? Icons.location_searching_rounded
                  : (inside ? Icons.check_circle_rounded : Icons.wrong_location_rounded),
              color: color,
              size: 20),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              d == null
                  ? (_vm.status == PunchStatus.locating
                      ? 'Getting a stable GPS location...'
                      : (_vm.error != null
                          ? 'GPS location unavailable. Tap refresh to retry.'
                          : 'Location not available yet. Tap refresh.'))
                  : 'Distance to teacher: ${d.round()} m'
                      '${accuracy > 0 ? '  (GPS ±${accuracy.round()} m)' : ''}',
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: AppSettings.text('Refresh location'),
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.refresh_rounded, color: color),
            onPressed: _vm.busy ? null : _vm.refreshLocation,
          ),
        ]),
      ),
    );
  }
}

class _PunchButton extends StatefulWidget {
  final PunchStatus status;
  final bool enabled;
  final VoidCallback onTap;
  const _PunchButton({required this.status, required this.enabled, required this.onTap});

  @override
  State<_PunchButton> createState() => _PunchButtonState();
}

class _PunchButtonState extends State<_PunchButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat(reverse: true);
  late final Animation<double> _scale =
      Tween<double>(begin: 1.0, end: 1.035).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.status == PunchStatus.locating || widget.status == PunchStatus.submitting;
    final active = widget.enabled && !busy;
    // Implicit animation: the button color turns green (accepted) or red (rejected).
    final Color color = !widget.enabled
        ? const Color(0xFF6B7280)
        : widget.status == PunchStatus.accepted
            ? AppColors.green
            : widget.status == PunchStatus.rejected
                ? AppColors.red
                : AppColors.primary;
    return ScaleTransition(
      scale: active ? _scale : const AlwaysStoppedAnimation<double>(1.0),
      child: GestureDetector(
        onTap: active ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOut,
          width: 176,
          height: 176,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [BoxShadow(color: color.withAlpha(100), blurRadius: 26, offset: const Offset(0, 10))],
          ),
          child: Center(
            child: busy
                ? const SizedBox(
                    width: 44, height: 44, child: CircularProgressIndicator(strokeWidth: 3.5, color: Colors.white))
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Icon(
                        widget.status == PunchStatus.accepted
                            ? Icons.check_rounded
                            : widget.status == PunchStatus.rejected
                                ? Icons.close_rounded
                                : Icons.my_location_rounded,
                        key: ValueKey(widget.status),
                        color: Colors.white,
                        size: 54,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(AppSettings.text('PUNCH IN'),
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17, letterSpacing: 1.2)),
                  ]),
          ),
        ),
      ),
    );
  }
}
