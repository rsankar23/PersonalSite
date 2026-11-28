import 'package:flutter/material.dart';

import '../state/workspace_state.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import 'new_task_dialog.dart';
import 'workspace_shell.dart';
import 'ws_widgets.dart';

String pad2(int n) => n.toString().padLeft(2, '0');

TextStyle _h(double size) =>
    AppText.sans(size, height: 1.3, weight: FontWeight.w600);

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    final s = WorkspaceScope.of(context);
    final loading = s.loading;

    final metrics = _Metrics(state: s, loading: loading, wide: wide);
    final agents = _Agents(state: s, loading: loading, wide: wide);
    final activity = _RecentActivity(state: s, loading: loading);
    final review = _ReviewInbox(state: s, loading: loading);
    final upNext = _UpNext(state: s, loading: loading);

    return WorkspaceShell(
      route: Routes.overview,
      crumb: 'Overview',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            wide: wide,
            eyebrow: 'PRIVATE WORKSPACE',
            title: 'A little focus. A clear next step.',
            subtitle: 'Your agents prepare the work. You decide what moves forward.',
            action: loading
                ? null
                : WsButton('New task',
                    icon: Icons.add,
                    primary: true,
                    onPressed: () => showNewTaskDialog(context)),
          ),
          const SizedBox(height: 28),
          const DemoBanner(),
          if (loading) ...[
            const SizedBox(height: 20),
            const _LoadingBanner(),
          ],
          const SizedBox(height: 20),
          metrics,
          const SizedBox(height: 28),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 710,
                  child: Column(
                    children: [agents, const SizedBox(height: 28), activity],
                  ),
                ),
                const SizedBox(width: 28),
                Expanded(
                  flex: 398,
                  child: Column(
                    children: [review, const SizedBox(height: 24), upNext],
                  ),
                ),
              ],
            )
          else
            Column(
              children: [
                agents,
                const SizedBox(height: 24),
                review,
                const SizedBox(height: 24),
                activity,
                const SizedBox(height: 24),
                upNext,
              ],
            ),
        ],
      ),
    );
  }
}

class _LoadingBanner extends StatelessWidget {
  const _LoadingBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.accentTint,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            padding: const EdgeInsets.all(7),
            decoration: const BoxDecoration(
                color: AppColors.accent, shape: BoxShape.circle),
            child: const CircularProgressIndicator(
                strokeWidth: 2, color: AppColors.onAccent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Opening your workspace…',
                    style: AppText.sans(12,
                        color: AppColors.accent,
                        height: 1.3,
                        weight: FontWeight.w500)),
                const SizedBox(height: 3),
                Text(
                    'Preparing sample agents, review items and tasks. No live accounts are being contacted.',
                    style: AppText.sans(11, color: AppColors.muted, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bone extends StatelessWidget {
  const _Bone({this.w, this.h = 10});
  final double? w;
  final double h;

  @override
  Widget build(BuildContext context) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(4)),
      );
}

// ------------------------------------------------------------------ metrics

class _Metrics extends StatelessWidget {
  const _Metrics(
      {required this.state, required this.loading, required this.wide});
  final WorkspaceState state;
  final bool loading;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('02', 'Agents configured', 'Medium & YouTube'),
      (
        pad2(state.itemsInProgress),
        'Items in progress',
        'Across both pipelines'
      ),
      (
        pad2(state.awaitingReview),
        'Awaiting your review',
        'Publishing remains locked'
      ),
      (
        pad2(state.openTasks.length),
        'Open tasks',
        '${state.openFor(Assignee.owner)} assigned to you'
      ),
    ];
    final cards = [
      for (final m in items) _Metric(m.$1, m.$2, m.$3, loading: loading)
    ];
    if (wide) {
      return Row(children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: 16),
          Expanded(child: cards[i]),
        ]
      ]);
    }
    return Column(children: [
      Row(children: [
        Expanded(child: cards[0]),
        const SizedBox(width: 12),
        Expanded(child: cards[1])
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: cards[2]),
        const SizedBox(width: 12),
        Expanded(child: cards[3])
      ]),
    ]);
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.value, this.label, this.note, {required this.loading});
  final String value, label, note;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return WsCard(
      radius: 4,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (loading)
                const _Bone(w: 38, h: 26)
              else
                Text(value, style: AppText.serif(32, height: 1)),
              if (!loading) const MonoLabel('DEMO', size: 8),
            ],
          ),
          const SizedBox(height: 10),
          Text(label, style: AppText.sans(12, height: 1.3)),
          const SizedBox(height: 9),
          if (loading)
            const _Bone(w: 90, h: 8)
          else
            Text(note,
                style: AppText.sans(10, color: AppColors.muted, height: 1.3)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- agents

class _Agents extends StatelessWidget {
  const _Agents(
      {required this.state, required this.loading, required this.wide});
  final WorkspaceState state;
  final bool loading;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final medium = _AgentCard(
      icon: Icons.edit_note_outlined,
      title: 'Medium blog agent',
      blurb: 'Research notes into considered, source-backed articles.',
      count: '${state.drafts.length} drafts',
      review: state.reviewDrafts,
      loading: loading,
      onManage: () => goTo(context, Routes.medium),
    );
    final youtube = _AgentCard(
      icon: Icons.movie_outlined,
      title: 'YouTube automation',
      blurb: 'From topic research to scripts and review-ready video.',
      count: '${state.videoCount} videos',
      review: state.videoAwaitingApproval ? 1 : 0,
      loading: loading,
      onManage: () => goTo(context, Routes.youtube),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Your agents', style: _h(14)),
            if (!loading)
              Text('02 configured · Demo mode',
                  style: AppText.sans(11, color: AppColors.muted)),
          ],
        ),
        const SizedBox(height: 14),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: medium),
              const SizedBox(width: 16),
              Expanded(child: youtube),
            ],
          )
        else ...[
          medium,
          const SizedBox(height: 16),
          youtube,
        ],
      ],
    );
  }
}

class _AgentCard extends StatelessWidget {
  const _AgentCard({
    required this.icon,
    required this.title,
    required this.blurb,
    required this.count,
    required this.review,
    required this.loading,
    required this.onManage,
  });

  final IconData icon;
  final String title, blurb, count;
  final int review;
  final bool loading;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    return WsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(4)),
                child: loading
                    ? null
                    : Icon(icon, size: 18, color: AppColors.muted),
              ),
              if (!loading) const StatusPill('Sandbox agent'),
            ],
          ),
          const SizedBox(height: 18),
          Text(title, style: AppText.serif(22, height: 1.1)),
          const SizedBox(height: 18),
          if (loading) ...[
            const _Bone(h: 10),
            const SizedBox(height: 10),
            const _Bone(w: 120, h: 10),
            const SizedBox(height: 18),
            const _Bone(h: 36),
          ] else ...[
            Text(blurb,
                style: AppText.sans(12, color: AppColors.muted, height: 1.6)),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.only(top: 16),
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.border))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(count,
                      style: AppText.sans(15, height: 1.2, weight: FontWeight.w500)),
                  if (review > 0)
                    StatusPill('$review to review', tone: PillTone.amber),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text('in the sample pipeline',
                style: AppText.sans(10, color: AppColors.muted)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.only(top: 14),
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.border))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Not connected',
                      style: AppText.sans(10, color: AppColors.muted)),
                  TextLink('Manage agent ↗',
                      style: AppText.sans(11, color: AppColors.accent),
                      onTap: onManage),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- activity

class _RecentActivity extends StatelessWidget {
  const _RecentActivity({required this.state, required this.loading});
  final WorkspaceState state;
  final bool loading;

  IconData _icon(ActivityKind k) => switch (k) {
        ActivityKind.draft => Icons.edit_note_outlined,
        ActivityKind.video => Icons.movie_outlined,
        ActivityKind.task => Icons.checklist_outlined,
        ActivityKind.person => Icons.person_outline,
      };

  @override
  Widget build(BuildContext context) {
    final rows = state.activity.take(6).toList();
    return WsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Recent activity', style: _h(14)),
              if (!loading)
                Text('Sample timeline',
                    style: AppText.sans(11, color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: 20),
          if (loading)
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Row(children: [
                  const _Bone(w: 30, h: 30),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          _Bone(w: 170, h: 9),
                          SizedBox(height: 8),
                          _Bone(w: 120, h: 8),
                        ]),
                  ),
                ]),
              )
          else
            for (final a in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: const BoxDecoration(
                          color: AppColors.surfaceMuted, shape: BoxShape.circle),
                      child: Icon(_icon(a.kind), size: 14, color: AppColors.muted),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.title, style: AppText.sans(12, height: 1.3)),
                          const SizedBox(height: 4),
                          Text(a.detail,
                              style: AppText.sans(10,
                                  color: AppColors.muted, height: 1.4)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    MonoLabel(a.time, size: 10),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ review inbox

class _ReviewInbox extends StatelessWidget {
  const _ReviewInbox({required this.state, required this.loading});
  final WorkspaceState state;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final items = <(String, String, VoidCallback)>[
      for (final d in state.drafts.where((d) => d.stage == DraftStage.review))
        (
          'ARTICLE · MEDIUM',
          d.title,
          () {
            state.selectDraft(d.id);
            goTo(context, Routes.medium);
          }
        ),
      if (state.videoAwaitingApproval)
        ('VIDEO · YOUTUBE', 'From prompt to pipeline',
            () => goTo(context, Routes.youtube)),
    ];

    const words = ['No', 'One', 'Two', 'Three', 'Four', 'Five', 'Six'];
    String word(int n) => n < words.length ? words[n] : '$n';
    final articles = state.reviewDrafts;
    final videos = state.videoAwaitingApproval ? 1 : 0;
    final parts = <String>[
      if (articles > 0) '${word(articles)} ${articles == 1 ? 'article' : 'articles'}',
      if (videos > 0) '${articles > 0 ? 'one' : 'One'} video',
    ];
    final blurb = items.isEmpty
        ? 'Nothing is waiting for your decision.'
        : '${parts.join(' and ')} ${items.length == 1 ? 'is' : 'are'} waiting for your decision.';

    return WsCard(
      color: AppColors.accentTint,
      borderColor: AppColors.accentTint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Your review, please.',
                  style: AppText.serif(22, color: AppColors.accent, height: 1.1)),
              if (!loading)
                MonoLabel(pad2(items.length), color: AppColors.accent),
            ],
          ),
          const SizedBox(height: 14),
          if (loading) ...[
            for (var i = 0; i < 3; i++)
              const Padding(
                padding: EdgeInsets.only(bottom: 18),
                child: _Bone(h: 12),
              ),
          ] else ...[
            Text(blurb,
                style: AppText.sans(12, color: AppColors.muted, height: 1.6)),
            const SizedBox(height: 14),
            for (final it in items)
              InkWell(
                onTap: it.$3,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: AppColors.accentLine))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MonoLabel(it.$1, color: AppColors.accent, size: 9),
                      const SizedBox(height: 7),
                      Text('${it.$2} ↗', style: AppText.sans(12, height: 1.3)),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            WsButton('Open review queue',
                primary: true,
                onPressed: () {
                  if (state.reviewDrafts > 0) {
                    goTo(context, Routes.medium);
                  } else {
                    goTo(context, Routes.youtube);
                  }
                }),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- up next

class _UpNext extends StatelessWidget {
  const _UpNext({required this.state, required this.loading});
  final WorkspaceState state;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final next = state.openTasks.toList()
      ..sort((a, b) => a.due.compareTo(b.due));
    final show = next.take(3).toList();

    return WsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Up next', style: _h(14)),
              if (!loading)
                TextLink('View all ↗',
                    style: AppText.sans(11, color: AppColors.muted),
                    onTap: () => goTo(context, Routes.tasks)),
            ],
          ),
          const SizedBox(height: 16),
          if (loading)
            for (var i = 0; i < 2; i++)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Row(children: [
                  _Bone(w: 20, h: 20),
                  SizedBox(width: 14),
                  Expanded(child: _Bone(h: 10)),
                ]),
              )
          else if (show.isEmpty)
            Text('All caught up.',
                style: AppText.sans(12, color: AppColors.muted))
          else
            for (final t in show)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: WsCheckbox(
                        value: t.isDone,
                        label: '',
                        onChanged: (_) => state.toggleTaskDone(t),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(t.title, style: AppText.sans(12, height: 1.3)),
                            const SizedBox(height: 3),
                            Text(
                                '${t.assignee.short} · ${WorkspaceState.dueLabel(t.due).replaceFirst('Today · ', 'Today, ')}',
                                style: AppText.sans(10,
                                    color: AppColors.muted, height: 1.3)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
