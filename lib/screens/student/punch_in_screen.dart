import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/db_service.dart';
import '../../services/location_service.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';
import 'student_result.dart';

class PunchInScreen extends StatefulWidget {
  final String sessionID;
  final Map<String, dynamic> session;
  const PunchInScreen({super.key, required this.sessionID, required this.session});

  @override
  State<PunchInScreen> createState() => _PunchInScreenState();
}

class _PunchInScreenState extends State<PunchInScreen> {
  bool _busy = false;
  bool _expired = false;
  Map<String, dynamic>? _result;

  Future<void> _punch() async {
    setState(() => _busy = true);
    try {
      final pos = await LocationService.current();
      final r = await Db.submitAttendance(widget.sessionID, pos.latitude, pos.longitude, mocked: pos.isMocked);
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) showMsg(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final expiry = (widget.session['expiryTime'] as Timestamp).toDate();
    final recStream = FirebaseFirestore.instance
        .collection('attendance_records')
        .doc('${widget.sessionID}_${Db.uid}')
        .snapshots();
    return Scaffold(
      appBar: gradientAppBar('${widget.session['className']}'),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: recStream,
              builder: (context, snap) {
                final rec = snap.data?.data();
                final done = rec != null && rec['status'] == 'present';
                final Map<String, dynamic>? result = done
                    ? {'accepted': true, 'message': 'Your attendance is recorded', 'distance': rec['distance']}
                    : _result;
                final canPunch = !_expired && !done;
                return Column(mainAxisSize: MainAxisSize.min, children: [
                  FadeSlideIn(
                    child: Text(
                      done
                          ? 'All set!'
                          : (_expired ? 'Session ended' : 'Tap to punch in'),
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Allowed radius: ${widget.session['radius']} m',
                      style: TextStyle(color: Theme.of(context).hintColor)),
                  const SizedBox(height: 26),
                  if (!done)
                    CountdownRing(
                      expiry: expiry,
                      size: 250,
                      color: AppColors.primary,
                      onDone: () => setState(() => _expired = true),
                      center: _PunchButton(enabled: canPunch, busy: _busy, onTap: _punch),
                    )
                  else
                    const SizedBox(height: 8),
                  const SizedBox(height: 22),
                  if (result != null) ResultCard(result: result),
                  if (result == null && !_expired)
                    Text(
                      'Your location is verified on the server.\nMake sure GPS is on and you are inside the classroom.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13),
                    ),
                  if (_expired && result == null)
                    const Text('This session has expired.', style: TextStyle(color: AppColors.red)),
                  if (result != null) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                      label: const Text('Back to home'),
                    ),
                  ],
                ]);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PunchButton extends StatefulWidget {
  final bool enabled;
  final bool busy;
  final VoidCallback onTap;
  const _PunchButton({required this.enabled, required this.busy, required this.onTap});

  @override
  State<_PunchButton> createState() => _PunchButtonState();
}

class _PunchButtonState extends State<_PunchButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && !widget.busy;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Transform.scale(
        scale: active ? 1 + 0.035 * Curves.easeInOut.transform(_c.value) : 1,
        child: child,
      ),
      child: GestureDetector(
        onTap: active ? widget.onTap : null,
        child: Container(
          width: 176,
          height: 176,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: widget.enabled
                ? const LinearGradient(
                    colors: [AppColors.navyDark, AppColors.primary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : const LinearGradient(colors: [Color(0xFF9CA3AF), Color(0xFF6B7280)]),
            boxShadow: [
              BoxShadow(
                color: (widget.enabled ? AppColors.primary : Colors.grey).withAlpha(100),
                blurRadius: 26,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Center(
            child: widget.busy
                ? const SizedBox(
                    width: 44,
                    height: 44,
                    child: CircularProgressIndicator(strokeWidth: 3.5, color: Colors.white),
                  )
                : const Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.my_location_rounded, color: Colors.white, size: 54),
                    SizedBox(height: 6),
                    Text('PUNCH IN',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17, letterSpacing: 1.2)),
                  ]),
          ),
        ),
      ),
    );
  }
}
