import 'package:flutter/material.dart';

import 'pages/resume_page.dart';
import 'state/workspace_state.dart';
import 'theme/tokens.dart';
import 'workspace/medium_page.dart';
import 'workspace/overview_page.dart';
import 'workspace/publications_page.dart';
import 'workspace/sign_in_page.dart';
import 'workspace/tasks_page.dart';
import 'workspace/workspace_shell.dart';
import 'workspace/youtube_page.dart';

void main() => runApp(const PersonalSiteApp());

class PersonalSiteApp extends StatefulWidget {
  const PersonalSiteApp({super.key});

  @override
  State<PersonalSiteApp> createState() => _PersonalSiteAppState();
}

class _PersonalSiteAppState extends State<PersonalSiteApp> {
  final _workspace = WorkspaceState();

  @override
  void dispose() {
    _workspace.dispose();
    super.dispose();
  }

  Route<dynamic> _route(RouteSettings settings) {
    final name = settings.name ?? Routes.home;

    Widget page;
    switch (name) {
      case Routes.signIn:
        page = _workspace.signedIn ? const OverviewPage() : const SignInPage();
      case Routes.overview:
      case Routes.medium:
      case Routes.publications:
      case Routes.youtube:
      case Routes.tasks:
        // Private pages require the (simulated) owner session.
        if (!_workspace.signedIn) {
          page = const SignInPage();
        } else {
          page = switch (name) {
            Routes.medium => const MediumPage(),
            Routes.publications => const PublicationsPage(),
            Routes.youtube => const YoutubePage(),
            Routes.tasks => const TasksPage(),
            _ => const OverviewPage(),
          };
        }
      default:
        page = const ResumePage();
    }

    // No transition: workspace navigation should feel like switching tabs.
    return PageRouteBuilder<void>(
      settings: settings,
      pageBuilder: (_, __, ___) => page,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
    );
  }

  @override
  Widget build(BuildContext context) {
    return WorkspaceScope(
      state: _workspace,
      child: MaterialApp(
        title: 'Revath Sankar — Personal Site',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: AppColors.background,
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.accent,
            surface: AppColors.background,
          ),
          snackBarTheme: SnackBarThemeData(
            backgroundColor: AppColors.ink,
            behavior: SnackBarBehavior.floating,
            contentTextStyle: AppText.sans(12, color: AppColors.background),
          ),
        ),
        initialRoute: Routes.home,
        onGenerateRoute: _route,
      ),
    );
  }
}
