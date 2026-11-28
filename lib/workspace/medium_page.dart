import 'package:flutter/material.dart';

import '../state/workspace_state.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import 'workspace_shell.dart';
import 'ws_widgets.dart';

class MediumPage extends StatefulWidget {
  const MediumPage({super.key});

  @override
  State<MediumPage> createState() => _MediumPageState();
}

class _MediumPageState extends State<MediumPage> {
  // Agent configuration is local, illustrative form state.
  String _focus = 'Applied AI & responsible systems';
  String _voice = 'Clear, technical, considered';
  String _length = '900–1,400 words';
  String _cadence = 'On demand';
  String _owner = 'Revath Sankar';

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    final s = WorkspaceScope.of(context);

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StageTiles(state: s),
        const SizedBox(height: 16),
        if (s.mediumRun != null) ...[
          _SimulatedRun(state: s, run: s.mediumRun!),
          const SizedBox(height: 16),
        ],
        _DraftList(state: s),
        if (s.mediumRun == null && s.selectedDraft != null) ...[
          const SizedBox(height: 16),
          _DraftPreview(state: s, draft: s.selectedDraft!),
        ],
      ],
    );

    final side = Column(
      children: [
        TitledCard(
          title: 'Medium connection',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const StatusPill('Not connected'),
              const SizedBox(height: 14),
              Text(
                'No publication or account is linked. Drafts shown here are sample content, not public posts.',
                style: AppText.sans(11, color: AppColors.muted, height: 1.6),
              ),
              const SizedBox(height: 16),
              WsButton('Connect Medium',
                  icon: Icons.link,
                  onPressed: () => demoSnack(
                      context, 'Demo mode. No Medium account can be connected.')),
            ],
          ),
        ),
        const SizedBox(height: 18),
        TitledCard(
          title: 'Agent configuration',
          trailing: Text('Demo',
              style: AppText.sans(11, color: AppColors.muted)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('Editorial focus'),
              WsSelect<String>(
                semanticLabel: 'Editorial focus',
                value: _focus,
                items: const [
                  'Applied AI & responsible systems',
                  'Healthcare and biomedical AI',
                  'Engineering practice notes',
                ],
                labelOf: (v) => v,
                onChanged: (v) => setState(() => _focus = v),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Writing voice'),
              WsSelect<String>(
                semanticLabel: 'Writing voice',
                value: _voice,
                items: const [
                  'Clear, technical, considered',
                  'Conversational and curious',
                  'Concise and direct',
                ],
                labelOf: (v) => v,
                onChanged: (v) => setState(() => _voice = v),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Target length'),
              WsSelect<String>(
                semanticLabel: 'Target length',
                value: _length,
                items: const ['600–900 words', '900–1,400 words', '1,400–2,000 words'],
                labelOf: (v) => v,
                onChanged: (v) => setState(() => _length = v),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Run cadence'),
              WsSelect<String>(
                semanticLabel: 'Run cadence',
                value: _cadence,
                items: const ['On demand', 'Weekly', 'Every two weeks'],
                labelOf: (v) => v,
                onChanged: (v) => setState(() => _cadence = v),
              ),
              const SizedBox(height: 6),
              Text('No scheduled runs in demo mode.',
                  style: AppText.sans(10, color: AppColors.muted)),
              const SizedBox(height: 14),
              const FieldLabel('Review owner'),
              WsSelect<String>(
                semanticLabel: 'Review owner',
                value: _owner,
                items: const ['Revath Sankar'],
                labelOf: (v) => v,
                onChanged: (v) => setState(() => _owner = v),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Require approval', style: AppText.sans(12)),
                      const SizedBox(height: 3),
                      Text('Always on · Owner controlled',
                          style: AppText.sans(10, color: AppColors.muted)),
                    ],
                  ),
                  const WsSwitch(value: true),
                ],
              ),
              const SizedBox(height: 16),
              WsButton('Save configuration',
                  onPressed: () => demoSnack(context,
                      'Configuration saved to this demo session only.')),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const ApprovalNote(),
      ],
    );

    return WorkspaceShell(
      route: Routes.medium,
      crumb: 'Medium agent',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            wide: wide,
            eyebrow: 'AGENT / WRITING',
            title: 'Medium blog agent',
            subtitle:
                'From research notes to thoughtful articles. Every draft comes back to you.',
            action: WsButton('New article brief',
                icon: Icons.add,
                primary: true,
                onPressed: () => _newBrief(context, s)),
          ),
          const SizedBox(height: 28),
          const DemoBanner(),
          const SizedBox(height: 24),
          _Tabs(wide: wide),
          const SizedBox(height: 24),
          SplitLayout(wide: wide, main: main, side: side),
        ],
      ),
    );
  }

  void _newBrief(BuildContext context, WorkspaceState s) {
    final c = TextEditingController();
    showWsDialog<void>(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final empty = c.text.trim().isEmpty;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const DialogHeader('NEW ARTICLE BRIEF / DEMO', 'What should the next article explore?',
                  subtitle: 'The brief is added as an idea. Nothing runs until you start a simulated run.'),
              const SizedBox(height: 20),
              const FieldLabel('Working title *'),
              TextField(
                controller: c,
                autofocus: true,
                style: AppText.sans(13, height: 1.3),
                decoration: wsInput(),
                onChanged: (_) => setD(() {}),
              ),
              const SizedBox(height: 22),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(spacing: 10, children: [
                  WsButton('Cancel', onPressed: () => Navigator.of(ctx).pop()),
                  WsButton('Add brief',
                      primary: true,
                      onPressed: empty
                          ? null
                          : () {
                              s.addIdea(c.text.trim());
                              Navigator.of(ctx).pop();
                            }),
                ]),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context) {
    Widget tab(String t, bool active) => Padding(
          padding: const EdgeInsets.only(right: 22),
          child: InkWell(
            onTap: active
                ? null
                : () => demoSnack(context, '$t is not part of this demo.'),
            child: Container(
              padding: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                      color: active ? AppColors.accent : Colors.transparent,
                      width: 2),
                ),
              ),
              child: Text(t,
                  style: AppText.sans(12,
                      color: active ? AppColors.accent : AppColors.muted,
                      height: 1.2)),
            ),
          ),
        );
    return Container(
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border))),
      child: Row(
        children: [
          tab('Draft pipeline', true),
          tab('Run history', false),
          if (wide) tab('Source library', false),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: StatusPill(wide ? 'Demo · Execution disabled' : 'Demo'),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- stage tiles

class _StageTiles extends StatelessWidget {
  const _StageTiles({required this.state});
  final WorkspaceState state;

  @override
  Widget build(BuildContext context) {
    final stages = DraftStage.values;
    return Row(
      children: [
        for (var i = 0; i < stages.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _StageTile(
              index: i + 1,
              stage: stages[i],
              count: state.countStage(stages[i]),
              selected: state.stageFilter == stages[i],
              onTap: () => state.setStageFilter(
                  state.stageFilter == stages[i] ? null : stages[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _StageTile extends StatelessWidget {
  const _StageTile({
    required this.index,
    required this.stage,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final DraftStage stage;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = switch (stage) {
      DraftStage.idea => 'Ideas',
      DraftStage.drafting => 'Drafting',
      DraftStage.review => 'In review',
      DraftStage.approved => 'Approved',
    };
    return Semantics(
      button: true,
      selected: selected,
      label: '$label, $count',
      child: Material(
        color: selected ? AppColors.accentTint : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(
              color: selected ? AppColors.accent : AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MonoLabel('0$index', size: 8),
                    Text('$count',
                        style: AppText.serif(20,
                            color: selected ? AppColors.accent : AppColors.ink,
                            height: 1)),
                  ],
                ),
                const SizedBox(height: 14),
                Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sans(11,
                        color: selected ? AppColors.accent : AppColors.ink,
                        height: 1.2)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- draft list

PillTone _stageTone(DraftStage s) => switch (s) {
      DraftStage.idea => PillTone.neutral,
      DraftStage.drafting => PillTone.blue,
      DraftStage.review => PillTone.amber,
      DraftStage.approved => PillTone.green,
    };

class _DraftList extends StatelessWidget {
  const _DraftList({required this.state});
  final WorkspaceState state;

  @override
  Widget build(BuildContext context) {
    final filter = state.stageFilter;
    final shown = state.drafts
        .where((d) => filter == null || d.stage == filter)
        .toList();
    final simulatingId = state.mediumRun?.draftId;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('All drafts · ${state.drafts.length}',
                    style: AppText.sans(13, height: 1.2, weight: FontWeight.w600)),
                PopupMenuButton<DraftStage?>(
                  tooltip: 'Filter by stage',
                  color: AppColors.surface,
                  onSelected: state.setStageFilter,
                  itemBuilder: (_) => [
                    PopupMenuItem(
                        value: null,
                        child: Text('All stages', style: AppText.sans(12))),
                    for (final st in DraftStage.values)
                      PopupMenuItem(
                          value: st,
                          child: Text(st.label, style: AppText.sans(12))),
                  ],
                  child: Text(
                      '${filter?.label ?? 'All stages'} ⌄',
                      style: AppText.sans(11, color: AppColors.muted)),
                ),
              ],
            ),
          ),
          if (shown.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.border))),
              child: Text('No drafts in this stage.',
                  style: AppText.sans(12, color: AppColors.muted)),
            ),
          for (final d in shown)
            _DraftRow(
              draft: d,
              selected: state.selectedDraftId == d.id,
              simulating: simulatingId == d.id,
              onTap: () => state.selectDraft(d.id),
            ),
        ],
      ),
    );
  }
}

class _DraftRow extends StatelessWidget {
  const _DraftRow({
    required this.draft,
    required this.selected,
    required this.simulating,
    required this.onTap,
  });

  final Draft draft;
  final bool selected;
  final bool simulating;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accentTint : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.description_outlined,
                    size: 16,
                    color: selected ? AppColors.accent : AppColors.muted),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(draft.title,
                        style: AppText.sans(12,
                            height: 1.3,
                            weight:
                                selected ? FontWeight.w600 : FontWeight.w400)),
                    const SizedBox(height: 4),
                    Text(draft.meta,
                        style: AppText.sans(10,
                            color: AppColors.muted, height: 1.4)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  StatusPill(simulating ? 'Simulating' : draft.stage.label,
                      tone: simulating ? PillTone.blue : _stageTone(draft.stage)),
                  const SizedBox(height: 5),
                  Text(draft.owner,
                      style: AppText.sans(10, color: AppColors.muted)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- simulated run

class _SimulatedRun extends StatelessWidget {
  const _SimulatedRun({required this.state, required this.run});
  final WorkspaceState state;
  final MediumRun run;

  static const _steps = [
    ('Research & references', 'Sample source notes prepared'),
    ('Outline', 'Article structure prepared'),
    ('Draft article', 'Expanding the model card examples'),
    ('Source & quality checks', 'Queued after the draft'),
    ('Owner review', 'Returns to Revath before approval'),
  ];

  String get _clock {
    final m = (run.seconds ~/ 60).toString().padLeft(2, '0');
    final s = (run.seconds % 60).toString().padLeft(2, '0');
    return '$m:$s simulated';
  }

  @override
  Widget build(BuildContext context) {
    final draft = state.draftById(run.draftId);
    final pct = (run.progress * 100).round();
    return WsCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              MonoLabel('SIMULATED RUN / MEDIUM', color: AppColors.accent),
              const StatusPill('Demo running', tone: PillTone.blue),
            ],
          ),
          const SizedBox(height: 14),
          Text(draft?.title ?? 'Untitled',
              style: AppText.serif(22, height: 1.1)),
          const SizedBox(height: 10),
          Text(
            'Preparing a sample draft from the existing outline. No agent is executing and no external service is being called.',
            style: AppText.sans(11, color: AppColors.muted, height: 1.6),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              MonoLabel('DEMO-MED-019 · 19 OCT · 18:45', size: 9),
              MonoLabel(_clock, color: AppColors.accent, size: 9),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Drafting · Stage ${run.stage.clamp(1, 5)} of 5',
                  style: AppText.sans(11, color: AppColors.accent)),
              Text('$pct%', style: AppText.sans(11, color: AppColors.accent)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: run.progress,
              minHeight: 4,
              color: AppColors.accent,
              backgroundColor: AppColors.border,
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < _steps.length; i++)
            _RunStep(
              index: i + 1,
              title: _steps[i].$1,
              detail: _steps[i].$2,
              status: i + 1 < run.stage
                  ? _StepStatus.complete
                  : i + 1 == run.stage
                      ? _StepStatus.active
                      : _StepStatus.queued,
            ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 10,
            children: [
              Text('Target: 900–1,400 words · Reviewer: Revath',
                  style: AppText.sans(10, color: AppColors.muted)),
              WsButton('Cancel simulation', onPressed: state.cancelMediumRun),
            ],
          ),
        ],
      ),
    );
  }
}

enum _StepStatus { complete, active, queued }

class _RunStep extends StatelessWidget {
  const _RunStep({
    required this.index,
    required this.title,
    required this.detail,
    required this.status,
  });

  final int index;
  final String title, detail;
  final _StepStatus status;

  @override
  Widget build(BuildContext context) {
    final marker = switch (status) {
      _StepStatus.complete => const Icon(Icons.check,
          size: 16, color: AppColors.greenText),
      _ => Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: status == _StepStatus.active
                ? AppColors.accentTint
                : AppColors.surfaceMuted,
            shape: BoxShape.circle,
          ),
          child: Text('$index',
              style: AppText.sans(9,
                  color: status == _StepStatus.active
                      ? AppColors.accent
                      : AppColors.muted,
                  height: 1)),
        ),
    };
    final pill = switch (status) {
      _StepStatus.complete => const StatusPill('Complete', tone: PillTone.green),
      _StepStatus.active => const StatusPill('In progress', tone: PillTone.blue),
      _StepStatus.queued => const StatusPill('Queued'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border))),
      child: Row(
        children: [
          SizedBox(width: 22, child: Center(child: marker)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.sans(12, height: 1.3)),
                const SizedBox(height: 2),
                Text(detail,
                    style: AppText.sans(10, color: AppColors.muted, height: 1.3)),
              ],
            ),
          ),
          pill,
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ draft preview

class _DraftPreview extends StatelessWidget {
  const _DraftPreview({required this.state, required this.draft});
  final WorkspaceState state;
  final Draft draft;

  @override
  Widget build(BuildContext context) {
    final inReview = draft.stage == DraftStage.review;
    final approved = draft.stage == DraftStage.approved;
    final canApprove = inReview && draft.sourcesComplete;

    return WsCard(
      padding: const EdgeInsets.all(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              MonoLabel('DRAFT PREVIEW / SAMPLE CONTENT', color: AppColors.accent),
              StatusPill(
                approved
                    ? 'Approved'
                    : inReview
                        ? 'Needs review'
                        : draft.stage.label,
                tone: approved
                    ? PillTone.green
                    : inReview
                        ? PillTone.amber
                        : _stageTone(draft.stage),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(draft.title, style: AppText.serif(26, height: 1.1)),
          ),
          const SizedBox(height: 10),
          Text(
            'Prepared by Medium agent · Draft ${draft.version} · Reviewer: Revath',
            style: AppText.sans(10, color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          Text(draft.excerpt, style: AppText.serif(18, height: 1.35)),
          if (draft.sources.isNotEmpty) ...[
            const SizedBox(height: 14),
            TextLink('Open full draft & sources ↗',
                style: AppText.sans(11, color: AppColors.accent),
                onTap: () => _showSources(context)),
          ],
          const SizedBox(height: 16),
          if (inReview)
            InfoBar(
              draft.sourcesComplete
                  ? '${draft.checkedCount} of ${draft.sources.length} sample references checked by Revath. Source review complete in this demo scenario.'
                  : '${draft.checkedCount} of ${draft.sources.length} sample references checked. Verify the remaining sources before approval.',
              icon: draft.sourcesComplete
                  ? Icons.info_outline
                  : Icons.error_outline,
              bg: draft.sourcesComplete ? AppColors.greenBg : AppColors.amberBg,
              fg: draft.sourcesComplete
                  ? AppColors.greenText
                  : AppColors.amberText,
            ),
          if (approved)
            const InfoBar(
              'Approved in this demo. Nothing was published, and no Medium account is connected.',
              bg: AppColors.greenBg,
              fg: AppColors.greenText,
            ),
          if (draft.stage == DraftStage.idea || draft.stage == DraftStage.drafting)
            InfoBar(
              draft.stage == DraftStage.idea
                  ? 'This is a topic brief. Start a simulated run to see how a draft would progress.'
                  : 'Outline complete. Start a simulated run to see the drafting stages.',
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (inReview) ...[
                WsButton('Request changes',
                    icon: Icons.chat_bubble_outline,
                    onPressed: () {
                      state.requestChanges(draft);
                      demoSnack(context, 'Revisions requested. Draft moved back to drafting.');
                    }),
                WsButton('Edit draft', onPressed: () => _edit(context)),
                WsButton(
                    'Approve draft',
                    icon: canApprove ? Icons.check : Icons.lock_outline,
                    primary: canApprove,
                    onPressed: canApprove ? () => _approve(context) : null),
              ],
              if (draft.stage == DraftStage.idea ||
                  draft.stage == DraftStage.drafting) ...[
                WsButton('Start simulated run',
                    icon: Icons.play_arrow,
                    primary: true,
                    onPressed: () => state.startMediumRun(draft)),
                WsButton('Edit draft', onPressed: () => _edit(context)),
              ],
            ],
          ),
          if (inReview && !canApprove) ...[
            const SizedBox(height: 10),
            Text(
              'Approval unlocks once every source is checked. Use “Open full draft & sources”.',
              style: AppText.sans(10, color: AppColors.muted, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  void _showSources(BuildContext context) {
    showWsDialog<void>(context, (ctx) {
      final s = WorkspaceScope.of(ctx);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DialogHeader('FULL DRAFT & SOURCES / DEMO', draft.title),
          const SizedBox(height: 16),
          Text(draft.excerpt,
              style: AppText.sans(12, color: AppColors.muted, height: 1.7)),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Source check',
                  style: AppText.sans(13, height: 1.2, weight: FontWeight.w600)),
              Text('${draft.checkedCount} / ${draft.sources.length} complete',
                  style: AppText.sans(11, color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < draft.sources.length; i++)
            WsCheckbox(
              value: draft.checks[i],
              label: draft.sources[i],
              onChanged: (_) => s.toggleSourceCheck(draft, i),
            ),
          const SizedBox(height: 18),
          Align(
            alignment: Alignment.centerRight,
            child: WsButton('Done', primary: true,
                onPressed: () => Navigator.of(ctx).pop()),
          ),
        ],
      );
    });
  }

  void _edit(BuildContext context) {
    final title = TextEditingController(text: draft.title);
    final body = TextEditingController(text: draft.excerpt);
    showWsDialog<void>(
      context,
      (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const DialogHeader('EDIT DRAFT / DEMO', 'Edit this sample draft'),
          const SizedBox(height: 18),
          const FieldLabel('Title'),
          TextField(
              controller: title,
              style: AppText.sans(13, height: 1.3),
              decoration: wsInput()),
          const SizedBox(height: 14),
          const FieldLabel('Opening paragraph'),
          TextField(
              controller: body,
              minLines: 3,
              maxLines: 6,
              style: AppText.sans(13, height: 1.5),
              decoration: wsInput()),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 10, children: [
              WsButton('Cancel', onPressed: () => Navigator.of(ctx).pop()),
              WsButton('Save edits', primary: true, onPressed: () {
                if (title.text.trim().isNotEmpty) {
                  draft.title = title.text.trim();
                }
                draft.excerpt = body.text.trim();
                state.touch();
                Navigator.of(ctx).pop();
              }),
            ]),
          ),
        ],
      ),
    );
  }

  void _approve(BuildContext context) {
    bool reviewed = false;
    showWsDialog<void>(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, setD) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const DialogHeader('OWNER CONFIRMATION / DEMO', 'Approve this draft?'),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.accentTint,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(draft.title, style: AppText.serif(20, height: 1.1)),
                  const SizedBox(height: 8),
                  Text(
                      'Draft ${draft.version} · ${draft.meta.split(' · ').first} · Prepared by Medium agent',
                      style: AppText.sans(10, color: AppColors.muted)),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Reviewer: Revath Sankar (owner)',
                          style: AppText.sans(11)),
                      const StatusPill('Awaiting confirmation',
                          tone: PillTone.amber),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Source check complete',
                    style: AppText.sans(12, height: 1.2, weight: FontWeight.w600)),
                StatusPill(
                    '${draft.checkedCount} / ${draft.sources.length} checked · Demo',
                    tone: PillTone.green),
              ],
            ),
            const SizedBox(height: 8),
            for (final s in draft.sources)
              WsCheckbox(value: true, label: s, onChanged: null),
            const SizedBox(height: 6),
            WsCheckbox(
              value: reviewed,
              label: 'I have reviewed this sample draft and its sources.',
              onChanged: (v) => setD(() => reviewed = v),
            ),
            const SizedBox(height: 14),
            const InfoBar(
              'Confirming will mark this sample draft as approved in the workspace. Approving does not publish. No Medium account is connected; publishing remains disabled.',
            ),
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(spacing: 10, runSpacing: 10, children: [
                WsButton('Keep reviewing',
                    onPressed: () => Navigator.of(ctx).pop()),
                WsButton('Confirm approval',
                    primary: true,
                    onPressed: reviewed
                        ? () {
                            state.approveDraft(draft);
                            Navigator.of(ctx).pop();
                          }
                        : null),
              ]),
            ),
            const SizedBox(height: 12),
            Text(
                'No approval has been recorded yet. This is a demo confirmation.',
                style: AppText.sans(10, color: AppColors.muted)),
          ],
        ),
      ),
    );
  }
}
