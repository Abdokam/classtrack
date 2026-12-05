import 'package:flutter/material.dart';

import '../../services/db_service.dart';
import '../../services/location_service.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';
import 'live_dashboard.dart';

class _QForm {
  final text = TextEditingController();
  final opts = List.generate(4, (_) => TextEditingController());
  int correct = 0;
}

/// Ready-made questions so the quiz mode can be demoed in one tap.
const _samples = [
  ['What protocol is used by HTTP?', 'TCP', 'UDP', 'ICMP', 'ARP', 0],
  ['Which widget builds a scrollable list in Flutter?', 'ListView', 'Container', 'Row', 'Stack', 0],
  ['Flutter apps are written in which language?', 'Java', 'Kotlin', 'Dart', 'Swift', 2],
  ['Which Firebase product is a NoSQL document database?', 'Firestore', 'Auth', 'Storage', 'Hosting', 0],
  ['Which formula gives the distance between two GPS points?', 'Pythagoras', 'Haversine', 'Bernoulli', 'Euler', 1],
];

class StartSessionScreen extends StatefulWidget {
  final String classID;
  final String className;
  const StartSessionScreen({super.key, required this.classID, required this.className});

  @override
  State<StartSessionScreen> createState() => _StartSessionScreenState();
}

class _StartSessionScreenState extends State<StartSessionScreen> {
  String _mode = 'punch_in';
  double _radius = 50;
  final _qs = List.generate(5, (_) => _QForm());
  bool _busy = false;

  void _fillSamples() {
    setState(() {
      for (int i = 0; i < 5; i++) {
        final s = _samples[i];
        _qs[i].text.text = s[0] as String;
        for (int o = 0; o < 4; o++) {
          _qs[i].opts[o].text = s[o + 1] as String;
        }
        _qs[i].correct = s[5] as int;
      }
    });
    showMsg(context, 'Sample questions added. You can edit them');
  }

  Future<void> _start() async {
    if (_mode == 'quiz') {
      for (final q in _qs) {
        if (q.text.text.trim().isEmpty || q.opts.any((o) => o.text.trim().isEmpty)) {
          return showMsg(context, 'Fill all 5 questions and their 4 options', error: true);
        }
      }
    }

    setState(() => _busy = true);
    try {
      final pos = await LocationService.current(); // teacher's classroom location
      final res = await Db.startSession({
        'classID': widget.classID,
        'mode': _mode,
        'latitude': pos.latitude,
        'longitude': pos.longitude,
        'radius': _radius.roundToDouble(),
        if (_mode == 'quiz')
          'questions': _qs
              .map((q) => {
                    'text': q.text.text.trim(),
                    'options': q.opts.map((o) => o.text.trim()).toList(),
                    'correctIndex': q.correct,
                  })
              .toList(),
      });
      if (!mounted) return;
      Navigator.pushReplacement(context, slideRoute(LiveDashboard(sessionID: res['sessionID'] as String)));
      return;
    } catch (e) {
      if (mounted) showMsg(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _modeTile(String mode, IconData icon, String title, String sub) {
    final sel = _mode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _mode = mode),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: sel ? AppColors.gradient : null,
            color: sel ? null : (isDark(context) ? const Color(0xFF182033) : Colors.white),
            boxShadow: [
              BoxShadow(
                color: sel ? AppColors.primary.withAlpha(90) : const Color(0x14101828),
                blurRadius: sel ? 18 : 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(children: [
            AnimatedScale(
              scale: sel ? 1.15 : 1,
              duration: const Duration(milliseconds: 240),
              child: Icon(icon, size: 34, color: sel ? Colors.white : AppColors.primary),
            ),
            const SizedBox(height: 8),
            Text(title,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: sel ? Colors.white : Theme.of(context).textTheme.bodyLarge?.color)),
            const SizedBox(height: 2),
            Text(sub,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: sel ? Colors.white70 : Theme.of(context).hintColor)),
          ]),
        ),
      ),
    );
  }

  Widget _questionCard(int i) {
    final q = _qs[i];
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.gradient),
            child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 10),
          const Text('Question', style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 12),
        AppField(controller: q.text, label: 'Question text', icon: Icons.help_outline_rounded),
        const SizedBox(height: 10),
        for (int o = 0; o < 4; o++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              GestureDetector(
                onTap: () => setState(() => q.correct = o),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 38,
                  height: 38,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: q.correct == o ? AppColors.green : Colors.transparent,
                    border: Border.all(color: q.correct == o ? AppColors.green : Colors.grey, width: 2),
                  ),
                  child: Icon(Icons.check_rounded, size: 20, color: q.correct == o ? Colors.white : Colors.grey),
                ),
              ),
              Expanded(
                child: AppField(
                  controller: q.opts[o],
                  label: 'Option ${String.fromCharCode(65 + o)}',
                  icon: Icons.short_text_rounded,
                ),
              ),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: gradientAppBar('New session • ${widget.className}'),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const SectionTitle('Attendance mode', icon: Icons.tune_rounded),
        FadeSlideIn(
          child: Row(children: [
            _modeTile('punch_in', Icons.touch_app_rounded, 'Punch-In', 'One tap to check in'),
            const SizedBox(width: 12),
            _modeTile('quiz', Icons.quiz_rounded, 'Quiz', '5 questions, 2 minutes'),
          ]),
        ),
        const SizedBox(height: 18),
        const SectionTitle('Allowed radius', icon: Icons.radar_rounded),
        FadeSlideIn(
          index: 1,
          child: AppCard(
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                AnimatedNumber(_radius,
                    style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w900, color: AppColors.primary)),
                const Padding(
                  padding: EdgeInsets.only(bottom: 8, left: 4),
                  child: Text('meters', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ]),
              Slider(
                value: _radius,
                min: 10,
                max: 300,
                divisions: 29,
                label: '${_radius.round()} m',
                onChanged: (v) => setState(() => _radius = v),
              ),
              Wrap(spacing: 8, children: [
                for (final r in [25, 50, 100, 200])
                  ChoiceChip(
                    label: Text('$r m'),
                    selected: _radius.round() == r,
                    onSelected: (_) => setState(() => _radius = r.toDouble()),
                  ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                const Icon(Icons.timer_rounded, size: 18, color: AppColors.orange),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Lasts exactly 2 minutes. Your current location is the center of the circle.',
                      style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                ),
              ]),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _mode != 'quiz'
              ? const SizedBox(width: double.infinity)
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(height: 6),
                  SectionTitle(
                    'Quiz questions',
                    icon: Icons.edit_note_rounded,
                    trailing: TextButton.icon(
                      onPressed: _fillSamples,
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                      label: const Text('Use samples'),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 10),
                    child: Text('Tap the circle next to the correct answer',
                        style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                  ),
                  for (int i = 0; i < 5; i++) _questionCard(i),
                ]),
        ),
        const SizedBox(height: 12),
        GradientButton(
          label: 'START ATTENDANCE',
          icon: Icons.play_arrow_rounded,
          loading: _busy,
          onPressed: _start,
        ),
        const SizedBox(height: 24),
      ]),
    );
  }
}
