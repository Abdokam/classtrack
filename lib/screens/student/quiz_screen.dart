import 'package:flutter/material.dart';
import '../../app_settings.dart';

import '../../models/models.dart';
import '../../repositories/interfaces.dart';
import '../../viewmodels/student_view_models.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';
import 'student_result.dart';

/// View of the quiz screen (Mode 2). All logic lives in [QuizViewModel].
class QuizScreen extends StatefulWidget {
  final SessionInfo session;
  final QuizViewModel? vm;
  const QuizScreen({super.key, required this.session, this.vm});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  late final QuizViewModel _vm = widget.vm ?? _make();

  QuizViewModel _make() {
    final d = AppDeps.current;
    return QuizViewModel(d.attendance, d.sessions, d.location, widget.session);
  }

  @override
  void initState() {
    super.initState();
    _vm.load();
  }

  @override
  void dispose() {
    if (widget.vm == null) _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final finished = _vm.result != null;
        return Scaffold(
          appBar: gradientAppBar('Quiz • ${widget.session.className}', actions: [
            if (!finished)
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration:
                        BoxDecoration(color: Colors.white.withAlpha(40), borderRadius: BorderRadius.circular(20)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.timer_rounded, size: 16, color: Colors.white),
                      const SizedBox(width: 6),
                      Countdown(
                        expiry: widget.session.expiryTime,
                        onDone: _vm.markExpired,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
          body: _vm.loading
              ? const Center(child: CircularProgressIndicator())
              : finished
                  ? _finishedView()
                  : _vm.expired
                      ? const Padding(
                          padding: EdgeInsets.all(32),
                          child: EmptyState(
                            icon: Icons.timer_off_rounded,
                            title: 'Time is up',
                            subtitle: 'The session expired before you submitted. You will be marked absent.',
                          ),
                        )
                      : _quizView(),
        );
      },
    );
  }

  Widget _finishedView() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ResultCard(result: _vm.result!),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back_rounded),
                label: Text(AppSettings.text('Back to home')),
              ),
            ]),
          ),
        ),
      );

  Widget _quizView() {
    if (_vm.questions.isEmpty) {
      return EmptyState(
        icon: Icons.help_outline_rounded,
        title: 'No questions found',
        subtitle: _vm.error ?? 'Ask your teacher to start the session again.',
      );
    }
    final count = QuizViewModel.questionCount;
    final q = _vm.questions[_vm.index < _vm.questions.length ? _vm.index : 0];
    final index = _vm.index;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Column(children: [
              Row(children: [
                Text('${AppSettings.text('Question')} ${index + 1} ${AppSettings.text('of')} $count', style: const TextStyle(fontWeight: FontWeight.w800)),
                const Spacer(),
                Text('${_vm.answeredCount} ${AppSettings.text('answered')}', style: TextStyle(color: Theme.of(context).hintColor)),
              ]),
              const SizedBox(height: 10),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: _vm.answeredCount / count),
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: v,
                    minHeight: 10,
                    color: AppColors.primary,
                    backgroundColor: AppColors.primary.withAlpha(36),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (int i = 0; i < count; i++)
                  GestureDetector(
                    onTap: () => _vm.goTo(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == index ? 30 : 12,
                      height: 12,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: _vm.answers[i] != null
                            ? AppColors.green
                            : (i == index ? AppColors.primary : Colors.grey.withAlpha(90)),
                      ),
                    ),
                  ),
              ]),
            ]),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(begin: const Offset(0.12, 0), end: Offset.zero).animate(anim),
                  child: child,
                ),
              ),
              child: ListView(
                key: ValueKey(index),
                padding: const EdgeInsets.all(20),
                children: [
                  AppCard(
                    padding: const EdgeInsets.all(20),
                    child: Text(q.text,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 4),
                  for (int o = 0; o < q.options.length; o++) _option(o, q.options[o]),
                ],
              ),
            ),
          ),
          if (_vm.error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(_vm.error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.red)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Row(children: [
              if (index > 0)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _vm.back,
                    icon: const Icon(Icons.arrow_back_rounded),
                    label: Text(AppSettings.text('Back')),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
              if (index > 0) const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: _vm.isLast
                    ? GradientButton(
                        label: _vm.canSubmit || _vm.submitting ? 'SUBMIT' : 'Answer all questions',
                        icon: Icons.send_rounded,
                        loading: _vm.submitting,
                        colors: const [Color(0xFF16A34A)],
                        onPressed: _vm.canSubmit ? _vm.submit : null,
                      )
                    : GradientButton(label: 'NEXT', icon: Icons.arrow_forward_rounded, onPressed: _vm.next),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _option(int o, String text) {
    final sel = _vm.answers[_vm.index] == o;
    return GestureDetector(
      onTap: () => _vm.select(o),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: sel ? AppColors.primary.withAlpha(30) : (isDark(context) ? const Color(0xFF182033) : Colors.white),
          border: Border.all(color: sel ? AppColors.primary : Colors.grey.withAlpha(70), width: sel ? 2 : 1),
        ),
        child: Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration:
                BoxDecoration(shape: BoxShape.circle, color: sel ? AppColors.primary : Colors.grey.withAlpha(50)),
            child: Text(String.fromCharCode(65 + o),
                style: TextStyle(fontWeight: FontWeight.w800, color: sel ? Colors.white : null)),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          AnimatedScale(
            scale: sel ? 1 : 0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            child: const Icon(Icons.check_circle_rounded, color: AppColors.primary),
          ),
        ]),
      ),
    );
  }
}
