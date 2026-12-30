import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:smartclass/screens/theme/theme_service.dart';
import 'package:smartclass/widgets/liquid_glass.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'quiz_review_page.dart';

class QuizPage extends StatefulWidget {
  final dynamic quizId;
  final String classId; // ✅ NEW

  const QuizPage({super.key, required this.quizId, required this.classId});

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  final supabase = Supabase.instance.client;

  // Data
  List<Map<String, dynamic>> questions = [];
  List<int> userAnswers = [];
  String subject = "Quiz";

  // State
  int currentIndex = 0;
  int selected = -1;

  // Timer
  static const int _totalQuizSeconds = 150;
  int seconds = _totalQuizSeconds;
  Timer? _timer;

  bool loading = true;

  // ---------- Lifecycle ----------
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _verifyMembershipAndFetch();
  }

  @override
  void dispose() {
    _timer?.cancel();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  // ---------- Fetch Quiz ----------
  Future<void> _fetchQuiz() async {
    try {
      final quizResponse = await supabase
          .rpc(
            'get_class_quizzes',
            params: {
              'p_class_id': widget.classId,
              'p_quiz_id': widget.quizId,
            },
          )
          .timeout(
            const Duration(seconds: 20),
            onTimeout: () => throw TimeoutException('Quiz fetch timed out'),
          );

      if (quizResponse is! Map) throw Exception('Quiz not found');
      final res = Map<String, dynamic>.from(quizResponse as Map);

      subject = (res['subject'] as String?)?.trim().isNotEmpty == true
          ? res['subject']
          : 'Quiz';

      final raw = res['questions'];
      if (raw is String) {
        questions = List<Map<String, dynamic>>.from(jsonDecode(raw));
      } else if (raw is List) {
        questions = List<Map<String, dynamic>>.from(raw);
      } else {
        throw Exception('Invalid question format');
      }

      userAnswers = List<int>.filled(questions.length, -1);

      if (!mounted) return;
      setState(() => loading = false);
      _startTimer();
    } catch (_) {
      if (!mounted) return;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).cardColor,
          content: Text('Failed to load quiz', style: TextStyle(color: Theme.of(context).dividerColor),),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      Navigator.pop(context);
    }
  }

  // ---------- Timer ----------
  void _startTimer() {
    _timer?.cancel();
    seconds = _totalQuizSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        seconds--;
        if (seconds <= 0) _submitQuiz();
      });
    });
  }

  // ---------- Navigation ----------
  void _onNext() {
    userAnswers[currentIndex] = selected;

    if (currentIndex < questions.length - 1) {
      setState(() {
        currentIndex++;
        selected = userAnswers[currentIndex];
      });
    } else {
      _submitQuiz();
    }
  }

  void _onPrevious() {
    userAnswers[currentIndex] = selected;

    if (currentIndex > 0) {
      setState(() {
        currentIndex--;
        selected = userAnswers[currentIndex];
      });
    }
  }

  // ---------- Submit ----------
  bool _isSubmitting = false;

  Future<void> _verifyMembershipAndFetch() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        Navigator.pop(context);
        return;
      }

      final membership = await supabase
          .from('class_members')
          .select('id')
          .eq('class_id', widget.classId)
          .eq('user_id', user.id)
          .maybeSingle();

      if (membership == null) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(
            backgroundColor: Theme.of(context).cardColor,
            content: Text('You are no longer part of this class', style: TextStyle(color: Theme.of(context).dividerColor),),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );

        Navigator.pop(context);
        return;
      }

      // ✅ Still enrolled → load quiz
      await _fetchQuiz();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).cardColor,
          content: Text(
            'Access check failed: $e',
            style: TextStyle(color: Theme.of(context).dividerColor),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      Navigator.pop(context);
    }
  }

  Future<void> _submitQuiz() async {
    if (_isSubmitting) return;
    _isSubmitting = true;
    _timer?.cancel();
    userAnswers[currentIndex] = selected;

    final user = supabase.auth.currentUser;
    if (user == null) {
      _isSubmitting = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Session expired. Please sign in again.')),
        );
      }
      return;
    }

    var score = 0;
    var totalQuestions = questions.length;
    dynamic resultId;

    try {
      final savedResult = await supabase
          .from('results')
          .insert({
            'quiz_id': widget.quizId,
            'class_id': widget.classId,
            'student_id': user.id,
            'answers': userAnswers,
          })
          .select('id, score, total_questions')
          .single();

      resultId = savedResult['id'];
      score = (savedResult['score'] as num).toInt();
      totalQuestions = (savedResult['total_questions'] as num).toInt();
    } catch (e) {
      _isSubmitting = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Theme.of(context).cardColor,
            content: Text(
              'Could not save quiz result. Please try submitting again. ($e)',
              style: TextStyle(color: Theme.of(context).dividerColor),
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
      return;
    }

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('🎉 Quiz Completed'),
        content: Text('Your score: $score/$totalQuestions'),
        actions: [
          TextButton(
            onPressed: resultId == null
                ? null
                : () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => QuizReviewPage(
                          quizId: widget.quizId,
                          classId: widget.classId,
                          resultId: resultId,
                        ),
                      ),
                    );
                  },
            child: const Text('Review Answers'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).primaryColor,
            ),
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).pop();
            },
            child: const Text('Close', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ---------- Helpers ----------
  String _formatMMSS(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Scaffold(
        body: Center(
          child: CircularProgressIndicator(
            color: Theme.of(context).primaryColor,
          ),
        ),
      );
    }

    final q = questions[currentIndex];
    final options = List<String>.from(q['options']);
    final timeProgress =
        seconds.clamp(0, _totalQuizSeconds) / _totalQuizSeconds;
    final liquidGlass =
        ThemeService.appStyleNotifier.value == AppStyle.liquidGlass;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          "$subject Quiz",
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w500,
          ),
        ),
        centerTitle: true,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ---------- HEADER ----------
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  (liquidGlass
                      ? LiquidGlass(
                    radius: 18,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    refract: false,
                    interactive: false,
                    child: Row(
                      children: [
                        Expanded(
                          child: _QuizProgressBar(
                            value: timeProgress,
                            liquidGlass: liquidGlass,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _formatMMSS(seconds),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).textTheme.bodyMedium?.color,
                          ),
                        ),
                      ],
                    ),
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: _QuizProgressBar(
                                value: timeProgress,
                                liquidGlass: false,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              _formatMMSS(seconds),
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.color,
                              ),
                            ),
                          ],
                        )),
                  const SizedBox(height: 16),
                  Text(
                    q['question'].toString(),
                    style: TextStyle(
                      fontSize: 22,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).textTheme.bodyMedium?.color,
                    ),
                  ),
                ],
              ),
            ),

            // ---------- OPTIONS ----------
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: options.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  return _OptionCard(
                    label: options[i],
                    selected: selected == i,
                    liquidGlass: liquidGlass,
                    onTap: () => setState(() => selected = i),
                  );
                },
              ),
            ),

            // ---------- FOOTER ----------
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Column(
                  children: [
                    _QuizProgressBar(
                      value: (currentIndex + 1) / questions.length,
                      liquidGlass: liquidGlass,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          'Q ${currentIndex + 1} of ${questions.length}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.color,
                          ),
                        ),
                        const Spacer(),
                        _QuizActionButton(
                          label: 'Previous',
                          onPressed: currentIndex == 0 ? null : _onPrevious,
                          liquidGlass: liquidGlass,
                        ),
                        const SizedBox(width: 10),
                        _QuizActionButton(
                          label: currentIndex == questions.length - 1
                              ? 'Submit'
                              : 'Next',
                          onPressed: selected != -1 ? _onNext : null,
                          liquidGlass: liquidGlass,
                          primary: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- OPTION CARD ----------
class _OptionCard extends StatelessWidget {
  final String label;
  final bool selected;
  final bool liquidGlass;
  final VoidCallback onTap;

  const _OptionCard({
    required this.label,
    required this.selected,
    required this.liquidGlass,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final card = Material(
      color: liquidGlass
          ? (selected
                ? Theme.of(context).primaryColor.withValues(alpha: 0.12)
                : Colors.transparent)
          : (selected
                ? Theme.of(context).splashColor.withAlpha((0.25 * 255).toInt())
                : Theme.of(context).cardColor),
      elevation: 2,
      shadowColor: Colors.black.withAlpha((0.06 * 255).toInt()),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? Theme.of(context).primaryColor : Colors.transparent,
          width: 2,
        ),
      ),
      child: InkWell(
        highlightColor: Colors.transparent,
        splashFactory: InkRipple.splashFactory,

        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Radio<bool>(
                value: true,
                groupValue: selected,
                onChanged: (_) => onTap(),
                activeColor: Theme.of(context).primaryColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 16,
                    color: Theme.of(context).textTheme.bodyMedium?.color,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!liquidGlass) return card;

    return LiquidGlass(
      radius: 14,
      padding: EdgeInsets.zero,
      refract: false,
      tint: selected
          ? Theme.of(context).primaryColor.withValues(alpha: 0.12)
          : null,
      child: card,
    );
  }
}

class _QuizProgressBar extends StatelessWidget {
  final double value;
  final bool liquidGlass;

  const _QuizProgressBar({required this.value, required this.liquidGlass});

  @override
  Widget build(BuildContext context) {
    final progress = value.clamp(0.0, 1.0).toDouble();
    final bar = SizedBox(
      height: 12,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(100),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Theme.of(context).primaryColor.withValues(alpha: 0.14),
            ),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress,
              child: ColoredBox(color: Theme.of(context).primaryColor),
            ),
          ],
        ),
      ),
    );

    // Same glass progress treatment used by the upload dialog.
    return liquidGlass
        ? LiquidGlass(
            radius: 20,
            padding: EdgeInsets.zero,
            refract: false,
            interactive: false,
            child: bar,
          )
        : ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: Colors.blue.shade100.withAlpha(220),
              valueColor: AlwaysStoppedAnimation<Color>(
                Theme.of(context).primaryColor,
              ),
            ),
          );
  }
}

class _QuizActionButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool liquidGlass;
  final bool primary;

  const _QuizActionButton({
    required this.label,
    required this.onPressed,
    required this.liquidGlass,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!liquidGlass) {
      return ElevatedButton(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: primary
              ? Theme.of(context).primaryColor
              : (onPressed == null ? Colors.grey.shade200 : Colors.white),
          foregroundColor: primary
              ? Colors.white
              : (onPressed == null ? Colors.grey : Colors.black87),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: primary ? BorderSide.none : const BorderSide(color: Colors.grey),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
        onPressed: onPressed,
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      );
    }

    final color = onPressed == null
        ? Colors.grey
        : (primary ? Theme.of(context).primaryColor : Theme.of(context).textTheme.bodyMedium?.color);
    return LiquidGlass(
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      refract: false,
      interactive: onPressed != null,
      onTap: onPressed,
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}
