import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:smartclass/models/login_model.dart';
import 'package:smartclass/screens/common_screen/profile_page.dart';
import 'package:smartclass/widgets/liquid_glass.dart';
import 'quiz_list_page.dart';
import '../common_screen/chatbot_page.dart';
import 'view_materials_page.dart';
import 'viewqnpdf.dart';
import 'notes_page.dart';
import 'analytics_dashboard.dart';
import 'package:smartclass/widgets/liquid_glass_navbar.dart';
import 'package:smartclass/screens/theme/theme_service.dart';

class StudentDashboard extends StatefulWidget {
  final Map<String, dynamic> cls; // ✅ selected class

  const StudentDashboard({super.key, required this.cls});

  @override
  State<StudentDashboard> createState() => _StudentDashboardState();
}

class _StudentDashboardState extends State<StudentDashboard> {
  int _selectedIndex = 0;

  late Box<LoginModel> loginBox;
  LoginModel? loginUser;

  // opacity helpers (unchanged)
  int a25 = (0.25 * 255).round();
  int a20 = (0.20 * 255).round();
  int a15 = (0.15 * 255).round();

  @override
  void initState() {
    super.initState();
    loginBox = Hive.box<LoginModel>('loginBox');
    // Use the same key as other parts of the app (UpdatePage writes to 'profile')
    loginUser = loginBox.get('profile');
  }

  // ---------------- NAV ----------------
  void _onNavTapped(int index) {
    /* if (index == 4) {
      pushWithAnimation(context, SemResultPage());
      return;
    } */
    if (_selectedIndex != index) {
      setState(() => _selectedIndex = index);
    }
  }

  // ---------------- DASHBOARD CARDS ----------------
  List<Widget> _buildAllCards() {
    final classId = widget.cls['id'];

    return [
      _dashboardCard(
        title: 'Start Quiz',
        subtitle: 'Test your knowledge',
        icon: Icons.menu_book_rounded,
        color: Colors.orange,
        onTap: () => pushWithAnimation(context, QuizListPage(classId: classId)),
      ),
      _dashboardCard(
        title: 'Ask Chatbot',
        subtitle: 'Instant smart help',
        icon: Icons.smart_toy_outlined,
        color: Colors.green,
        onTap: () => pushWithAnimation(context, ChatbotPage(classId: classId)),
      ),
      _dashboardCard(
        title: 'View Materials',
        subtitle: 'Access study resources',
        icon: Icons.picture_as_pdf,
        color: Colors.blue,
        onTap: () =>
            pushWithAnimation(context, ViewMaterialsPage(classId: classId)),
      ),
      _dashboardCard(
        title: 'Question Banks',
        subtitle: 'Practice with QNs',
        icon: Icons.folder_copy_rounded,
        color: Colors.purple,
        onTap: () =>
            pushWithAnimation(context, ViewMaterialsQNPage(classId: classId)),
      ),
      _dashboardCard(
        title: 'Notes',
        subtitle: 'Personal study notes',
        icon: Icons.edit_note_rounded,
        color: const Color(0xFF3559C7),
        onTap: () => pushWithAnimation(context, NotesPage(classId: classId)),
      ),
      _dashboardCard(
        title: 'Analytics',
        subtitle: 'Track your progress',
        icon: Icons.bar_chart_rounded,
        color: Colors.red,
        onTap: () =>
            pushWithAnimation(context, AnalyticsDashboard(classId: classId)),
      ),
    ];
  }

  // ---------------- CARD UI (UNCHANGED) ----------------
  Widget _dashboardCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final useLiquidGlass =
        ThemeService.appStyleNotifier.value == AppStyle.liquidGlass;
    final cardContent = Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: color.withAlpha(a15),
            child: Icon(icon, color: color, size: 30),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).textTheme.bodySmall?.color,
            ),
          ),
        ],
      ),
    );

    if (useLiquidGlass) {
      return LiquidGlass(
        onTap: onTap,
        radius: 20,
        padding: EdgeInsets.zero,
        refract: false,
        child: cardContent,
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: color.withAlpha(a25),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(color: color.withAlpha(a20), width: 1.2),
        ),
        child: cardContent,
      ),
    );
  }

  // ---------------- ANIMATION ----------------
  static const _curve = Cubic(0.22, 0.61, 0.36, 1.0);
  static final _slideTween = Tween<Offset>(
    begin: const Offset(1, 0),
    end: Offset.zero,
  );

  Future<dynamic> pushWithAnimation(BuildContext context, Widget page) {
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

  // ---------------- BOTTOM NAV FILTER ----------------
  List<Widget> _getVisibleCards(List<Widget> all) {
    switch (_selectedIndex) {
      case 1:
        return [all[2], all[3]];
      case 2:
        return [all[0]];
      case 3:
        return [all[1]];
      default:
        return all;
    }
  }

  // ---------------- BUILD ----------------
  @override
  Widget build(BuildContext context) {
    final className = widget.cls['name'] ?? 'Class';
    final name = loginUser?.name ?? 'Student';

    return ValueListenableBuilder<AppStyle>(
      valueListenable: ThemeService.appStyleNotifier,
      builder: (context, style, _) {
        final useLiquidGlass = style == AppStyle.liquidGlass;

        return Scaffold(
          extendBody: useLiquidGlass,
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(
              className,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.info_outline_rounded),
                onPressed: () {
                  pushWithAnimation(context, ProfilePage(cls: widget.cls));
                },
              ),
            ],
          ),
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(
              top: 16,
              left: 16,
              right: 16,
              bottom: 0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  "Welcome $name 👋",
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).textTheme.bodyMedium?.color,
                  ),
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    const double cardWidth = 220;
                    const double cardHeight = 200;
                    final int crossAxisCount =
                        (constraints.maxWidth ~/ 260).clamp(1, 4);
                    final visibleCards =
                        _getVisibleCards(_buildAllCards());

                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 1,
                        mainAxisSpacing: 20,
                        crossAxisSpacing: 20,
                        mainAxisExtent: cardHeight,
                      ).copyWith(crossAxisCount: crossAxisCount),
                      itemCount: visibleCards.length,
                      itemBuilder: (context, index) {
                        return Center(
                          child: SizedBox(
                            width: cardWidth,
                            height: cardHeight,
                            child: visibleCards[index],
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          ),
          bottomNavigationBar: useLiquidGlass
              ? LiquidGlassNavBar(
                  currentIndex: _selectedIndex,
                  onTap: _onNavTapped,
                  items: const [
                    LiquidGlassNavItem(
                      icon: Icons.home_rounded,
                      label: 'Home',
                    ),
                    LiquidGlassNavItem(
                      icon: Icons.picture_as_pdf_rounded,
                      label: 'Materials',
                    ),
                    LiquidGlassNavItem(
                      icon: Icons.quiz_rounded,
                      label: 'Quiz',
                    ),
                    LiquidGlassNavItem(
                      icon: Icons.chat_rounded,
                      label: 'Chat',
                    ),
                  ],
                )
              : Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .scaffoldBackgroundColor
                        .withAlpha((0.85 * 255).round()),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(25),
                      topRight: Radius.circular(25),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Theme.of(context)
                            .shadowColor
                            .withAlpha((0.05 * 255).round()),
                        blurRadius: 10,
                        offset: const Offset(0, -3),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(25),
                      topRight: Radius.circular(25),
                    ),
                    child: NavigationBar(
                      height: 70,
                      backgroundColor:
                          Theme.of(context).cardColor.withAlpha((0.7 * 255).round()),
                      indicatorColor: Theme.of(context)
                          .primaryColor
                          .withAlpha((0.25 * 255).round()),
                      selectedIndex: _selectedIndex,
                      onDestinationSelected: _onNavTapped,
                      labelBehavior:
                          NavigationDestinationLabelBehavior.onlyShowSelected,
                      labelTextStyle: WidgetStateProperty.all(
                        TextStyle(color: Theme.of(context).primaryColor),
                      ),
                      destinations: [
                        NavigationDestination(
                          icon: const Icon(Icons.home_outlined),
                          label: "Home",
                          selectedIcon: Icon(
                            Icons.home,
                            color: Theme.of(context).primaryColor,
                          ),
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: "Materials",
                          selectedIcon: Icon(
                            Icons.picture_as_pdf,
                            color: Theme.of(context).primaryColor,
                          ),
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.quiz_outlined),
                          label: "Quiz",
                          selectedIcon: Icon(
                            Icons.quiz,
                            color: Theme.of(context).primaryColor,
                          ),
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.chat_outlined),
                          label: "Chat",
                          selectedIcon: Icon(
                            Icons.chat,
                            color: Theme.of(context).primaryColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}
