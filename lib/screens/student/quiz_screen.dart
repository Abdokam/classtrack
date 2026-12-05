import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/db_service.dart';
import '../../services/location_service.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';
import 'student_result.dart';

class QuizScreen extends StatefulWidget {
  final String sessionID;
  final Map<String, dynamic> session;
  const QuizScreen({super.key, required this.sessionID, required this.session});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  List<Map<String, dynamic>> _questions = [];
  final List<int?> _answers = List.filled(5, null);
  bool _loading = true;
  bool _busy = false;
  bool _expired = false;
  int _index = 0;
  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('attendance_sessions')
          .doc(widget.sessionID)
          .collection('questions')
          .orderBy('index')
          .get();
      _questions = snap.docs.map((d) => d.data()).toList();
    } catch (e) {
      if (mounted) showMsg(context, '$e', error: true);
    }
    if (mounted) setState(() => _loading = false);
  }

  bool get _allAnswered => _answers.every((a) => a != null);
  int get _answered => _answers.where((a) => a != null).length;

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      final pos = await LocationService.current();
      final r = await Db.submitAttendance(
        widget.sessionID,
        pos.latitude,
        pos.longitude,
        answers: _answers.map((a) => a!).toList(),
        mocked: pos.isMocked,
      );
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) showMsg(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final expiry = (widget.session['expiryTime'] as Timestamp).toDate();
    final finished = _result != null;
    return Scaffold(
      appBar: gradientAppBar('Quiz • ${widget.session['className']}', actions: [
        if (!finished)
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: Colors.white.withAlpha(40), borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.timer_rounded, size: 16, color: Colors.white),
                  const SizedBox(width: 6),
                  Countdown(
                    expiry: expiry,
                    onDone: () => setState(() => _expired = true),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ]),
              ),
            ),
          ),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : finished
              ? _finishedView()
              : _expired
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
  }

  Widget _finishedView() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ResultCard(result: _result!),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Back to home'),
              ),
            ]),
          ),
        ),
      );

  Widget _quizView() {
    if (_questions.isEmpty) {
      return const EmptyState(
        icon: Icons.help_outline_rounded,
        title: 'No questions found',
        subtitle: 'Ask your teacher to start the session again.',
      );
    }
    final count = _questions.length;
    final q = _questions[_index];
    final options = List<String>.from(q['options'] as List);
    final isLast = _index == count - 1;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Column(children: [
              Row(children: [
                Text('Question ${_index + 1} of $count', style: const TextStyle(fontWeight: FontWeight.w800)),
                const Spacer(),
                Text('$_answered answered', style: TextStyle(color: Theme.of(context).hintColor)),
              ]),
              const SizedBox(height: 10),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: _answered / count),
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
                    onTap: () => setState(() => _index = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _index ? 30 : 12,
                      height: 12,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: _answers[i] != null
                            ? AppColors.green
                            : (i == _index ? AppColors.primary : Colors.grey.withAlpha(90)),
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
                key: ValueKey(_index),
                padding: const EdgeInsets.all(20),
                children: [
                  AppCard(
                    padding: const EdgeInsets.all(20),
                    child: Text('${q['text']}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 4),
                  for (int o = 0; o < options.length; o++) _option(o, options[o]),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Row(children: [
              if (_index > 0)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() => _index--),
                    icon: const Icon(Icons.arrow_back_rounded),
                    label: const Text('Back'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
              if (_index > 0) const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: isLast
                    ? GradientButton(
                        label: _allAnswered ? 'SUBMIT' : 'Answer all questions',
                        icon: Icons.send_rounded,
                        loading: _busy,
                        colors: const [Color(0xFF22C55E), Color(0xFF15803D)],
                        onPressed: _allAnswered ? _submit : null,
                      )
                    : GradientButton(
                        label: 'NEXT',
                        icon: Icons.arrow_forward_rounded,
                        onPressed: () => setState(() => _index++),
                      ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _option(int o, String text) {
    final sel = _answers[_index] == o;
    return GestureDetector(
      onTap: () => setState(() => _answers[_index] = o),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: sel
              ? AppColors.primary.withAlpha(30)
              : (isDark(context) ? const Color(0xFF182033) : Colors.white),
          border: Border.all(color: sel ? AppColors.primary : Colors.grey.withAlpha(70), width: sel ? 2 : 1),
        ),
        child: Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: sel ? AppColors.primary : Colors.grey.withAlpha(50)),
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
