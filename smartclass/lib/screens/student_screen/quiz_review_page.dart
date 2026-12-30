import 'dart:async';

import 'package:flutter/material.dart';
import 'package:smartclass/screens/theme/theme_service.dart';
import 'package:smartclass/widgets/liquid_glass.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class QuizReviewPage extends StatefulWidget {
  final dynamic quizId;
  final String classId;
  final dynamic resultId;

  const QuizReviewPage({
    super.key,
    required this.quizId,
    required this.classId,
    this.resultId,
  });

  @override
  State<QuizReviewPage> createState() => _QuizReviewPageState();
}

class _QuizReviewPageState extends State<QuizReviewPage> {
  final supabase = Supabase.instance.client;
  late Future<Map<String, dynamic>> _reviewFuture;

  @override
  void initState() {
    super.initState();
    _reviewFuture = _fetchReview();
  }

  Future<Map<String, dynamic>> _fetchReview() async {
    final user = supabase.auth.currentUser;
    if (user == null) throw Exception('Please sign in again.');

    dynamic response;
    try {
      response = await supabase
          .rpc(
            'get_student_quiz_review',
            params: {
              'p_class_id': widget.classId,
              'p_quiz_id': widget.quizId,
              if (widget.resultId != null) 'p_result_id': widget.resultId,
            },
          )
          .timeout(
            const Duration(seconds: 20),
            onTimeout: () => throw TimeoutException('Review fetch timed out'),
          );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202') {
        throw Exception(
          'Quiz review is not enabled on the database yet. Apply the latest Supabase migration, then tap Retry.',
        );
      }
      rethrow;
    }

    if (response is! Map) throw Exception('Invalid quiz review response');
    return Map<String, dynamic>.from(response);
  }

  void _retry() {
    setState(() {
      _reviewFuture = _fetchReview();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'Quiz Review',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
        ),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _reviewFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: CircularProgressIndicator(
                color: Theme.of(context).primaryColor,
              ),
            );
          }
          if (snapshot.hasError) {
            return _ReviewMessage(
              title: 'Could not load review',
              message: snapshot.error.toString().replaceFirst('Exception: ', ''),
              onRetry: _retry,
            );
          }
          return _ReviewContent(review: snapshot.data!);
        },
      ),
    );
  }
}

class _ReviewContent extends StatelessWidget {
  final Map<String, dynamic> review;

  const _ReviewContent({required this.review});

  @override
  Widget build(BuildContext context) {
    final rawQuestions = review['questions'];
    final questions = rawQuestions is List
        ? rawQuestions.map((q) => Map<String, dynamic>.from(q as Map)).toList()
        : <Map<String, dynamic>>[];
    final score = _asInt(review['score']);
    final total = _asInt(review['total_questions'], fallback: questions.length);
    final unanswered = questions.where((q) => _answerIndex(q['selected']) == null).length;
    final correct = score.clamp(0, total).toInt();
    final incorrect = (total - correct - unanswered).clamp(0, total).toInt();
    final percentage = total == 0 ? 0.0 : correct / total * 100;
    final subject = (review['subject'] ?? 'Quiz').toString();

    return ValueListenableBuilder<AppStyle>(
      valueListenable: ThemeService.appStyleNotifier,
      builder: (context, style, _) {
        final liquid = style == AppStyle.liquidGlass;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            _SummaryCard(
              subject: subject,
              score: correct,
              total: total,
              incorrect: incorrect,
              unanswered: unanswered,
              percentage: percentage,
              liquid: liquid,
            ),
            const SizedBox(height: 18),
            ...questions.asMap().entries.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _QuestionReviewCard(
                      number: entry.key + 1,
                      question: entry.value,
                      liquid: liquid,
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String subject;
  final int score;
  final int total;
  final int incorrect;
  final int unanswered;
  final double percentage;
  final bool liquid;

  const _SummaryCard({
    required this.subject,
    required this.score,
    required this.total,
    required this.incorrect,
    required this.unanswered,
    required this.percentage,
    required this.liquid,
  });

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(subject, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Answer summary', style: TextStyle(color: Theme.of(context).textTheme.bodySmall?.color)),
          const SizedBox(height: 18),
          Row(
            children: [
              _SummaryMetric(value: '$score/$total', label: 'Score', color: Theme.of(context).primaryColor),
              _SummaryMetric(value: '${percentage.toStringAsFixed(0)}%', label: 'Percentage', color: Theme.of(context).primaryColor),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _SummaryMetric(value: '$score', label: 'Correct', color: Colors.green),
              _SummaryMetric(value: '$incorrect', label: 'Incorrect', color: Colors.red),
              _SummaryMetric(value: '$unanswered', label: 'Unanswered', color: Colors.orange),
            ],
          ),
        ],
      ),
    );
    return _ReviewSurface(liquid: liquid, radius: 20, child: child);
  }
}

class _SummaryMetric extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _SummaryMetric({required this.value, required this.label, required this.color});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).textTheme.bodySmall?.color)),
          ],
        ),
      );
}

class _QuestionReviewCard extends StatelessWidget {
  final int number;
  final Map<String, dynamic> question;
  final bool liquid;

  const _QuestionReviewCard({required this.number, required this.question, required this.liquid});

  @override
  Widget build(BuildContext context) {
    final options = question['options'] is List
        ? List<String>.from(question['options'].map((e) => e.toString()))
        : <String>[];
    final selected = _answerIndex(question['selected']);
    final correct = _answerIndex(question['answer']);
    final unanswered = selected == null;
    final isCorrect = !unanswered && selected == correct;
    final stateColor = unanswered ? Colors.orange : (isCorrect ? Colors.green : Colors.red);
    final stateLabel = unanswered ? 'Unanswered' : (isCorrect ? 'Correct' : 'Incorrect');
    final explanation = question['explanation']?.toString().trim() ?? '';

    return _ReviewSurface(
      liquid: liquid,
      radius: 18,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text('Question $number', style: TextStyle(fontWeight: FontWeight.w800, color: Theme.of(context).primaryColor))),
                _StatusChip(label: stateLabel, color: stateColor),
              ],
            ),
            const SizedBox(height: 10),
            Text(question['question']?.toString() ?? 'Question unavailable', style: const TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            _AnswerLine(
              label: 'Your Answer',
              answer: selected == null ? 'Not answered' : _optionText(options, selected),
              color: stateColor,
              icon: unanswered ? Icons.remove_circle_outline : (isCorrect ? Icons.check_circle : Icons.cancel),
            ),
            const SizedBox(height: 10),
            _AnswerLine(
              label: 'Correct Answer',
              answer: _optionText(options, correct),
              color: Colors.green,
              icon: Icons.check_circle_outline,
            ),
            if (explanation.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Explanation', style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).primaryColor)),
              const SizedBox(height: 4),
              Text(explanation, style: TextStyle(height: 1.3, color: Theme.of(context).textTheme.bodyMedium?.color)),
            ],
          ],
        ),
      ),
    );
  }
}

class _AnswerLine extends StatelessWidget {
  final String label;
  final String answer;
  final Color color;
  final IconData icon;

  const _AnswerLine({required this.label, required this.answer, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(color: Theme.of(context).textTheme.bodyMedium?.color, height: 1.3),
                children: [
                  TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: answer),
                ],
              ),
            ),
          ),
        ],
      );
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w800)),
        ),
      );
}

class _ReviewSurface extends StatelessWidget {
  final bool liquid;
  final double radius;
  final Widget child;

  const _ReviewSurface({required this.liquid, required this.radius, required this.child});

  @override
  Widget build(BuildContext context) {
    if (liquid) {
      return LiquidGlass(radius: radius, padding: EdgeInsets.zero, refract: false, child: child);
    }
    return Card(
      margin: EdgeInsets.zero,
      elevation: 1,
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      child: child,
    );
  }
}

class _ReviewMessage extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback onRetry;

  const _ReviewMessage({required this.title, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppStyle>(
        valueListenable: ThemeService.appStyleNotifier,
        builder: (context, style, _) {
          final retry = style == AppStyle.liquidGlass
              ? LiquidGlass(
                  radius: 999,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 14,
                  ),
                  refract: false,
                  onTap: onRetry,
                  child: Text(
                    'Retry',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              : FilledButton(
                  onPressed: onRetry,
                  child: const Text('Retry'),
                );

          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.assignment_late_outlined, size: 48),
                  const SizedBox(height: 12),
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  retry,
                ],
              ),
            ),
          );
        },
      );
}

int _asInt(dynamic value, {int fallback = 0}) => value is num ? value.toInt() : int.tryParse('$value') ?? fallback;

int? _answerIndex(dynamic value) {
  if (value == null) return null;
  final parsed = value is num ? value.toInt() : int.tryParse(value.toString());
  return parsed == null || parsed < 0 ? null : parsed;
}

String _optionText(List<String> options, int? index) {
  if (index == null) return 'Unavailable';
  return index >= 0 && index < options.length ? options[index] : 'Unavailable';
}
