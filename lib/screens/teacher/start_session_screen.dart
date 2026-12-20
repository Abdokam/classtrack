import 'package:flutter/material.dart';
import '../../app_settings.dart';

import '../../models/models.dart';
import '../../repositories/interfaces.dart';
import '../../viewmodels/teacher_view_models.dart';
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
  final StartSessionViewModel? vm;
  const StartSessionScreen({super.key, required this.classID, required this.className, this.vm});

  @override
  State<StartSessionScreen> createState() => _StartSessionScreenState();
}

class _StartSessionScreenState extends State<StartSessionScreen> {
  late final StartSessionViewModel _vm = widget.vm ?? _make();
  final _qs = List.generate(5, (_) => _QForm());
  final _title = TextEditingController();

  StartSessionViewModel _make() {
    final d = AppDeps.current;
    return StartSessionViewModel(d.sessions, d.location, d.ai);
  }

  @override
  void dispose() {
    if (widget.vm == null) _vm.dispose();
    super.dispose();
  }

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

  /// Cloud AI: the draft only fills the editable fields. Nothing is saved until the teacher starts the session.
  Future<void> _generate() async {
    final err = await _vm.generate(_title.text);
    if (!mounted) return;
    if (err != null) {
      showMsg(context, err, error: true);
      return;
    }
    setState(() {
      for (int i = 0; i < 5 && i < _vm.generated.length; i++) {
        final d = _vm.generated[i];
        _qs[i].text.text = d.text;
        for (int o = 0; o < 4; o++) {
          _qs[i].opts[o].text = d.options[o];
        }
        _qs[i].correct = d.correctIndex;
      }
    });
    showMsg(context, 'AI draft added. Review and edit the questions before starting');
  }

  List<QuizDraft> _drafts() => _qs
      .map((q) => QuizDraft(
            text: q.text.text.trim(),
            options: q.opts.map((o) => o.text.trim()).toList(),
            correctIndex: q.correct,
          ))
      .toList();

  Future<void> _start() async {
    final id = await _vm.start(widget.classID, _drafts());
    if (!mounted) return;
    if (id == null) {
      if (_vm.error != null) showMsg(context, _vm.error!, error: true);
      return;
    }
    Navigator.pushReplacement(context, slideRoute(LiveDashboard(sessionID: id)));
  }

  Widget _modeTile(String mode, IconData icon, String title, String sub) {
    final sel = _vm.mode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () => _vm.setMode(mode),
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
            Text(AppSettings.text(title),
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: sel ? Colors.white : Theme.of(context).textTheme.bodyLarge?.color)),
            const SizedBox(height: 2),
            Text(AppSettings.text(sub),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: sel ? Colors.white70 : Theme.of(context).hintColor)),
          ]),
        ),
      ),
    );
  }

  Widget _aiCard() {
    final avg = _vm.avgLatencyMs;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.auto_awesome_rounded, color: AppColors.accent),
          SizedBox(width: 8),
          Text(AppSettings.text('AI quiz draft'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ]),
        const SizedBox(height: 4),
        Text(AppSettings.text('Type the lecture title and the AI drafts 5 questions. You review and edit them before starting.'),
            style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
        const SizedBox(height: 12),
        AppField(controller: _title, label: 'Lecture title', icon: Icons.school_rounded),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _vm.generating ? null : _generate,
          icon: _vm.generating
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.auto_awesome_rounded),
          label: Text(_vm.generating ? 'Generating...' : 'Generate 5 questions with AI'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          alignment: Alignment.topCenter,
          child: _vm.lastLatencyMs == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    'Draft ready in ${(_vm.lastLatencyMs! / 1000).toStringAsFixed(1)} s'
                    '  |  runs: ${_vm.aiLatenciesMs.length}  |  avg ${((avg ?? 0) / 1000).toStringAsFixed(1)} s',
                    style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
        ),
      ]),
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
          Text(AppSettings.text('Question'), style: TextStyle(fontWeight: FontWeight.w800)),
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
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => Scaffold(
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
                  AnimatedNumber(_vm.radius,
                      style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w900, color: AppColors.primary)),
                  Padding(
                    padding: EdgeInsets.only(bottom: 8, left: 4),
                    child: Text(AppSettings.text('meters'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ]),
                Slider(
                  value: _vm.radius,
                  min: 10,
                  max: 300,
                  divisions: 29,
                  label: '${_vm.radius.round()} m',
                  onChanged: _vm.setRadius,
                ),
                Wrap(spacing: 8, children: [
                  for (final r in [25, 50, 100, 200])
                    ChoiceChip(
                      label: Text('$r m'),
                      selected: _vm.radius.round() == r,
                      onSelected: (_) => _vm.setRadius(r.toDouble()),
                    ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  const Icon(Icons.timer_rounded, size: 18, color: AppColors.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(AppSettings.text('Lasts exactly 2 minutes. Your current location is the center of the circle.'),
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
            child: _vm.mode != 'quiz'
                ? const SizedBox(width: double.infinity)
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const SizedBox(height: 6),
                    _aiCard(),
                    SectionTitle(
                      'Quiz questions',
                      icon: Icons.edit_note_rounded,
                      trailing: TextButton.icon(
                        onPressed: _fillSamples,
                        icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                        label: Text(AppSettings.text('Use samples')),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 10),
                      child: Text(AppSettings.text('Tap the circle next to the correct answer'),
                          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                    ),
                    for (int i = 0; i < 5; i++) _questionCard(i),
                  ]),
          ),
          const SizedBox(height: 12),
          GradientButton(
            label: 'START ATTENDANCE',
            icon: Icons.play_arrow_rounded,
            loading: _vm.starting,
            onPressed: _start,
          ),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}
