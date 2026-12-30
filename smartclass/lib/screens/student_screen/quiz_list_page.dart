import 'dart:async';
import 'package:flutter/material.dart';
import 'package:smartclass/screens/common_screen/error_page.dart';
import 'package:smartclass/widgets/liquid_dropdown.dart';
import 'package:smartclass/widgets/liquid_glass.dart';
import 'package:smartclass/screens/theme/theme_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'quiz_page.dart';
import 'quiz_review_page.dart';

class QuizListPage extends StatefulWidget {
  final String classId; // ✅ NEW

  const QuizListPage({
    super.key,
    required this.classId,
  });

  @override
  State<QuizListPage> createState() => _QuizListPageState();
}

class _QuizListPageState extends State<QuizListPage>
    with TickerProviderStateMixin {
  final supabase = Supabase.instance.client;

  late Future<List<Map<String, dynamic>>> _quizzesFuture;

  late final AnimationController _listController;
  late final Animation<double> _listAnimation;

  String _filterOption = 'All';
  final List<String> _filterOptions = ['All', 'Finished', 'Unfinished'];

  @override
  void initState() {
    super.initState();

    _listController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _listAnimation = CurvedAnimation(
      parent: _listController,
      curve: Curves.easeOut,
    );

    _quizzesFuture = _fetchQuizzes().then((list) {
      if (mounted) _listController.forward(from: 0);
      return list;
    });
  }

  @override
  void dispose() {
    _listController.dispose();
    super.dispose();
  }

  // ---------------- NAV ANIMATION ----------------
  static const _curve = Cubic(0.22, 0.61, 0.36, 1.0);
  static final _slideTween = Tween<Offset>(
    begin: const Offset(1, 0),
    end: Offset.zero,
  );

  Future<void> pushWithAnimation(BuildContext context, Widget page) {
    return Navigator.push(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, __, ___) => page,
        transitionsBuilder: (_, animation, __, child) {
          final curved = CurvedAnimation(parent: animation, curve: _curve);
          return SlideTransition(
            position: _slideTween.animate(curved),
            child: child,
          );
        },
      ),
    );
  }

  // ---------------- FETCH QUIZZES (CLASS-BASED) ----------------
  Future<List<Map<String, dynamic>>> _fetchQuizzes() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return [];

      // ✅ quizzes for this class only
      final quizzesResult = await supabase
          .rpc(
            'get_class_quizzes',
            params: {'p_class_id': widget.classId},
          )
          .timeout(
            const Duration(seconds: 20),
            onTimeout: () => throw TimeoutException('Quiz fetch timed out'),
          );

      if (quizzesResult is! List) {
        throw Exception('Invalid quiz list response');
      }

      // attempts by this student
      final attempts = await supabase
          .from('results')
          .select('id, quiz_id, score, created_at')
          .eq('student_id', user.id)
          .order('created_at', ascending: false)
          .timeout(
            const Duration(seconds: 20),
            onTimeout: () => throw TimeoutException('Result fetch timed out'),
          );

      // latest attempt per quiz
      final Map<dynamic, Map<String, dynamic>> latestAttemptByQuiz = {};
      for (final a in attempts) {
        latestAttemptByQuiz.putIfAbsent(a['quiz_id'], () => a);
      }

      final quizList = quizzesResult
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      for (final quiz in quizList) {
        final attempt = latestAttemptByQuiz[quiz['id']];
        quiz['attempted'] = attempt != null;
        quiz['score'] = attempt?['score'];
        quiz['result_id'] = attempt?['id'];
      }

      return quizList;
    } catch (e) {
      rethrow;
    }
  }

  // ---------------- FILTER ----------------
  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> quizzes) {
    bool attemptedOf(Map q) => (q['attempted'] as bool?) ?? false;

    if (_filterOption == 'Finished') {
      return quizzes.where((q) => attemptedOf(q)).toList();
    } else if (_filterOption == 'Unfinished') {
      return quizzes.where((q) => !attemptedOf(q)).toList();
    }
    return quizzes;
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return 'Unknown';
    final dt = raw is DateTime ? raw : DateTime.tryParse(raw.toString());
    if (dt == null) return 'Unknown';
    final local = dt.toLocal();
    return
        "${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} "
        "${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}";
  }

  // ---------------- CARD ----------------
  Widget _buildQuizCard(Map<String, dynamic> quiz) {
    final subject = quiz['subject'] ?? 'Unknown Subject';
    final attempted = quiz['attempted'] ?? false;
    final score = quiz['score'];

    final slideTween = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).chain(CurveTween(curve: Curves.easeOut));

    final onTap = () {
      if (attempted) {
        pushWithAnimation(
          context,
          QuizReviewPage(
            quizId: quiz['id'],
            classId: widget.classId,
            resultId: quiz['result_id'],
          ),
        );
        return;
      }
      pushWithAnimation(
        context,
        QuizPage(quizId: quiz['id'], classId: widget.classId),
      ).then((_) {
        setState(() {
          _quizzesFuture = _fetchQuizzes().then((list) {
            if (mounted) _listController.forward(from: 0);
            return list;
          });
        });
      });
    };

    final tile = ListTile(
      splashColor: Theme.of(context).primaryColor.withOpacity(0.1),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      title: Text(
        subject,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: attempted
              ? Theme.of(context).textTheme.bodySmall?.color
              : Theme.of(context).textTheme.bodyMedium?.color,
        ),
      ),
      subtitle: Text(
        "Created: ${_formatDate(quiz['created_at'])}"
        "${attempted && score != null ? "\nScore: $score" : ""}",
        style: const TextStyle(color: Colors.grey),
      ),
      trailing: attempted
          ? const Icon(Icons.check_circle, color: Colors.green)
          : Icon(Icons.arrow_forward_ios, color: Theme.of(context).primaryColor),
      onTap: onTap,
    );

    return FadeTransition(
      opacity: _listAnimation,
      child: SlideTransition(
        position: _listAnimation.drive(slideTween),
        child: ValueListenableBuilder<AppStyle>(
          valueListenable: ThemeService.appStyleNotifier,
          builder: (context, style, _) {
            if (style == AppStyle.liquidGlass) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: LiquidGlassTile(
                  title: tile.title!,
                  subtitle: tile.subtitle,
                  trailing: tile.trailing,
                  leading: tile.leading,
                  onTap: onTap,
                ),
              );
            }

            return Card(
              clipBehavior: Clip.antiAlias,
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: attempted ? Colors.green : Colors.blue,
                  width: 1.5,
                ),
              ),
              color: attempted
                  ? Theme.of(context).disabledColor
                  : Theme.of(context).cardColor,
              child: tile,
            );
          },
        ),
      ),
    );
  }

  // ---------------- BUILD ----------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          "Available Quizzes",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
        ),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Column(
        children: [
          // Filter
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Text("Filter: ",
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 12),
                ValueListenableBuilder<AppStyle>(
                  valueListenable: ThemeService.appStyleNotifier,
                  builder: (context, style, _) {
                    if (style == AppStyle.liquidGlass) {
                      return LiquidDropdown<String>(
                        width: 210,
                        value: _filterOption,
                        items: _filterOptions
                            .map(
                              (option) => LiquidDropdownItem<String>(
                                value: option,
                                label: option,
                              ),
                            )
                            .toList(),
                        onChanged: (value) =>
                            setState(() => _filterOption = value),
                      );
                    }

                    return DropdownButton<String>(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      borderRadius: BorderRadius.circular(12),
                      dropdownColor: Theme.of(context).cardColor,
                      style: TextStyle(
                        color: Theme.of(context).textTheme.bodyMedium?.color,
                        fontWeight: FontWeight.w500,
                      ),
                      elevation: 1,
                      focusColor: Colors.blue.shade50,
                      value: _filterOption,
                      items: _filterOptions
                          .map(
                            (option) => DropdownMenuItem(
                              value: option,
                              child: Text(option),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _filterOption = value);
                        }
                      },
                    );
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _quizzesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(
                    child: CircularProgressIndicator(
                        color: Theme.of(context).primaryColor),
                  );
                }

                if (snapshot.hasError) {
                  return SmartClassErrorPage(
                    type: SmartClassErrorPage.mapToType(snapshot.error),
                    error: snapshot.error,
                    stackTrace: snapshot.stackTrace,
                    onRetry: () {
                      setState(() {
                        _quizzesFuture = _fetchQuizzes().then((list) {
                          if (mounted) _listController.forward(from: 0);
                          return list;
                        });
                      });
                    },
                  );
                }

                final quizzes = _applyFilter(snapshot.data ?? []);

                if (quizzes.isEmpty) {
                  return Center(
                    child: Text(
                      "No quizzes available for this filter.",
                      style: TextStyle(
                        fontSize: 16,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    final refreshed = await _fetchQuizzes();
                    if (!mounted) return;
                    setState(() {
                      _quizzesFuture = Future.value(refreshed);
                      _listController.forward(from: 0);
                    });
                  },
                  color: Theme.of(context).primaryColor,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: quizzes.length,
                    itemBuilder: (_, i) => _buildQuizCard(quizzes[i]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
