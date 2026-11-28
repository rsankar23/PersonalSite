import 'package:flutter/material.dart';

import '../state/workspace_state.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import 'ws_widgets.dart';

class Routes {
  static const home = '/';
  static const signIn = '/workspace/sign-in';
  static const overview = '/workspace';
  static const medium = '/workspace/medium';
  static const publications = '/workspace/publications';
  static const youtube = '/workspace/youtube';
  static const tasks = '/workspace/tasks';
}

void goTo(BuildContext context, String route) {
  Navigator.of(context).pushReplacementNamed(route);
}

class _NavItem {
  const _NavItem(this.route, this.label, this.icon);
  final String route;
  final String label;
  final IconData icon;
}

const _items = [
  _NavItem(Routes.overview, 'Overview', Icons.dashboard_outlined),
  _NavItem(Routes.medium, 'Medium agent', Icons.edit_note_outlined),
  _NavItem(Routes.publications, 'Publications', Icons.article_outlined),
  _NavItem(Routes.youtube, 'YouTube agent', Icons.movie_outlined),
  _NavItem(Routes.tasks, 'Tasks', Icons.checklist_outlined),
];

/// Frame shared by all signed-in workspace pages.
class WorkspaceShell extends StatelessWidget {
  const WorkspaceShell({
    super.key,
    required this.route,
    required this.crumb,
    required this.child,
  });

  final String route;
  final String crumb;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    final state = WorkspaceScope.of(context);

    final body = DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.heroTop, AppColors.background],
          stops: [0, 0.45],
        ),
      ),
      child: Column(
      children: [
        _TopBar(crumb: crumb, wide: wide),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
                horizontal: wide ? 40 : 18, vertical: wide ? 32 : 24),
            child: child,
          ),
        ),
      ],
    ));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  _Sidebar(route: route, state: state),
                  Expanded(child: body),
                ],
              )
            : Column(
                children: [
                  _MobileHeader(route: route, state: state),
                  Expanded(child: body),
                ],
              ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.crumb, required this.wide});
  final String crumb;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      padding: EdgeInsets.symmetric(horizontal: wide ? 40 : 18),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border))),
      child: Row(
        children: [
          Expanded(
            child: Text('Workspace  /  $crumb',
                overflow: TextOverflow.ellipsis,
                style: AppText.sans(11, color: AppColors.muted, height: 1.2)),
          ),
          Text('Demo data', style: AppText.sans(11, color: AppColors.accent, height: 1.2)),
          if (wide) ...[
            const SizedBox(width: 14),
            const MonoLabel('19 OCT 2026 · SAMPLE DAY'),
          ],
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.route, required this.state});
  final String route;
  final WorkspaceState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 224,
      color: AppColors.dark,
      padding: const EdgeInsets.fromLTRB(20, 30, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Identity(),
          const SizedBox(height: 30),
          Padding(
            padding: const EdgeInsets.only(left: 0, bottom: 10),
            child: MonoLabel('OPERATIONS', color: AppColors.darkMuted),
          ),
          for (final i in _items)
            _SideLink(item: i, selected: i.route == route, state: state),
          const SizedBox(height: 22),
          const _SandboxNote(),
          const Spacer(),
          const Divider(color: AppColors.darkBorder, height: 1),
          const _PublicResumeLink(),
          const Divider(color: AppColors.darkBorder, height: 1),
          const SizedBox(height: 14),
          _UserRow(state: state),
        ],
      ),
    );
  }
}

class _Identity extends StatelessWidget {
  const _Identity();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text('rs.',
            style: AppText.serif(26, color: AppColors.ink, height: 1.1)),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Revath Sankar',
                style:
                    AppText.sans(12, color: AppColors.ink, height: 1.2)),
            const SizedBox(height: 4),
            MonoLabel('PERSONAL WORKSPACE',
                color: AppColors.darkMuted, size: 8),
          ],
        ),
      ],
    );
  }
}

class _SideLink extends StatelessWidget {
  const _SideLink(
      {required this.item, required this.selected, required this.state});
  final _NavItem item;
  final bool selected;
  final WorkspaceState state;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onAccent : AppColors.darkMuted;
    final count = item.route == Routes.tasks ? state.openTasks.length : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? AppColors.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: selected ? null : () => goTo(context, item.route),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            child: Row(
              children: [
                Icon(item.icon, size: 16, color: fg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(item.label,
                      style: AppText.sans(12, color: fg, height: 1.2)),
                ),
                if (count != null)
                  Text('$count',
                      style: AppText.mono(9, color: fg, height: 1.2)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SandboxNote extends StatelessWidget {
  const _SandboxNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.darkBorder),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MonoLabel('SANDBOX / DEMO', color: AppColors.darkMuted, size: 9),
          const SizedBox(height: 10),
          Text('A quiet place to plan, draft and review.',
              style: AppText.sans(11, color: AppColors.darkMuted, height: 1.5)),
          const SizedBox(height: 10),
          Text('Publishing is disabled ↗',
              style: AppText.sans(11, color: AppColors.ink, height: 1.3)),
        ],
      ),
    );
  }
}

class _PublicResumeLink extends StatelessWidget {
  const _PublicResumeLink();

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => goTo(context, Routes.home),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            const Icon(Icons.north_east, size: 13, color: AppColors.darkMuted),
            const SizedBox(width: 10),
            Text('View public resume',
                style: AppText.sans(11, color: AppColors.darkMuted, height: 1.2)),
          ],
        ),
      ),
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.state});
  final WorkspaceState state;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
              color: AppColors.darkBorder, shape: BoxShape.circle),
          child: Text('RS',
              style: AppText.sans(9, color: AppColors.ink, height: 1)),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Revath Sankar',
                style:
                    AppText.sans(11, color: AppColors.ink, height: 1.2)),
            const SizedBox(height: 3),
            Row(
              children: [
                Text('Owner · ',
                    style: AppText.sans(10,
                        color: AppColors.darkMuted, height: 1.2)),
                TextLink(
                  'Sign out',
                  style: AppText.sans(10,
                      color: AppColors.darkMuted, height: 1.2),
                  onTap: () {
                    state.signOut();
                    goTo(context, Routes.signIn);
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// Compact header with horizontally scrolling tabs for narrow screens.
class _MobileHeader extends StatelessWidget {
  const _MobileHeader({required this.route, required this.state});
  final String route;
  final WorkspaceState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.dark,
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _Identity(),
              const Spacer(),
              TextLink(
                'Resume ↗',
                style: AppText.sans(11, color: AppColors.darkMuted, height: 1.2),
                onTap: () => goTo(context, Routes.home),
              ),
              const SizedBox(width: 16),
              TextLink(
                'Sign out',
                style: AppText.sans(11, color: AppColors.darkMuted, height: 1.2),
                onTap: () {
                  state.signOut();
                  goTo(context, Routes.signIn);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final i in _items)
                  _MobileTab(
                    item: i,
                    selected: i.route == route,
                    count: i.route == Routes.tasks ? state.openTasks.length : null,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileTab extends StatelessWidget {
  const _MobileTab({required this.item, required this.selected, this.count});
  final _NavItem item;
  final bool selected;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.accent : AppColors.darkMuted;
    return InkWell(
      onTap: selected ? null : () => goTo(context, item.route),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
                color: selected ? AppColors.accent : Colors.transparent,
                width: 3),
          ),
        ),
        child: Row(
          children: [
            Icon(item.icon, size: 16, color: fg),
            const SizedBox(width: 8),
            Text(item.label, style: AppText.sans(12, color: fg, height: 1.2)),
            if (count != null) ...[
              const SizedBox(width: 8),
              Text('$count', style: AppText.mono(9, color: fg, height: 1.2)),
            ],
          ],
        ),
      ),
    );
  }
}
