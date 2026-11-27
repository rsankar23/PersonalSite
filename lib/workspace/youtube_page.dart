import 'package:flutter/material.dart';

import '../state/workspace_state.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import 'workspace_shell.dart';
import 'ws_widgets.dart';

class YoutubePage extends StatefulWidget {
  const YoutubePage({super.key});

  @override
  State<YoutubePage> createState() => _YoutubePageState();
}

class _YoutubePageState extends State<YoutubePage> {
  bool _reviewed = false;

  String _focus = 'Practical AI explainers';
  String _format = '16:9 · 5–8 minute explainer';
  String _cadence = 'Manual · On demand';
  String _owner = 'Revath Sankar';

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    final s = WorkspaceScope.of(context);

    final main = Column(
      children: [
        if (s.ytPhase != YtRunPhase.idle) ...[
          _RunCard(state: s),
          const SizedBox(height: 18),
        ],
        _ApprovalQueue(
          state: s,
          reviewed: _reviewed,
          onReviewed: (v) => setState(() => _reviewed = v),
        ),
      ],
    );

    final side = Column(
      children: [
        WsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Channel connection',
                      style: AppText.sans(14,
                          height: 1.3, weight: FontWeight.w600)),
                  const StatusPill('Not connected'),
                ],
              ),
              const SizedBox(height: 14),
              Text('Demo studio', style: AppText.serif(26, height: 1.1)),
              const SizedBox(height: 10),
              Text(
                'Illustrative channel only. No live channel, uploads or audience data are connected.',
                style: AppText.sans(11, color: AppColors.muted, height: 1.6),
              ),
              const SizedBox(height: 16),
              WsButton('Connect YouTube',
                  icon: Icons.link,
                  onPressed: () => demoSnack(context,
                      'Demo mode. No YouTube channel can be connected.')),
            ],
          ),
        ),
        const SizedBox(height: 18),
        TitledCard(
          title: 'Agent configuration',
          trailing:
              Text('Demo', style: AppText.sans(11, color: AppColors.muted)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FieldLabel('Content focus'),
              WsSelect<String>(
                semanticLabel: 'Content focus',
                value: _focus,
                items: const [
                  'Practical AI explainers',
                  'Healthcare AI case studies',
                  'Engineering walkthroughs',
                ],
                labelOf: (v) => v,
                onChanged: (v) => setState(() => _focus = v),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Video format'),
              WsSelect<String>(
                semanticLabel: 'Video format',
                value: _format,
                items: const [
                  '16:9 · 5–8 minute explainer',
                  '16:9 · 10–15 minute deep dive',
                  '9:16 · Short',
                ],
                labelOf: (v) => v,
                onChanged: (v) => setState(() => _format = v),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Production cadence'),
              WsSelect<String>(
                semanticLabel: 'Production cadence',
                value: _cadence,
                items: const ['Manual · On demand', 'Weekly', 'Every two weeks'],
                labelOf: (v) => v,
                onChanged: (v) => setState(() => _cadence = v),
              ),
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
                  Text('Auto-publish', style: AppText.sans(12)),
                  const StatusPill('Off · Locked'),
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
      route: Routes.youtube,
      crumb: 'YouTube agent',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            wide: wide,
            eyebrow: 'AGENT / VIDEO',
            title: 'YouTube automation agent',
            subtitle:
                'A deliberate workflow for topics, scripts and video. Never publish on autopilot.',
            action: WsButton('New video brief',
                icon: Icons.add,
                primary: true,
                onPressed: () => _newBrief(context, s)),
          ),
          const SizedBox(height: 28),
          const DemoBanner(),
          const SizedBox(height: 24),
          _Workflow(state: s, wide: wide),
          const SizedBox(height: 24),
          SplitLayout(
              wide: wide, main: main, side: side, mainFlex: 700, sideFlex: 369),
        ],
      ),
    );
  }

  void _newBrief(BuildContext context, WorkspaceState s) {
    final c = TextEditingController();
    showWsDialog<void>(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, setD) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const DialogHeader('NEW VIDEO BRIEF / DEMO', 'What should the next video explain?',
                subtitle: 'The brief joins the topic research column. Nothing runs automatically.'),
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
                    onPressed: c.text.trim().isEmpty
                        ? null
                        : () {
                            s.addTopic(c.text.trim());
                            Navigator.of(ctx).pop();
                          }),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- workflow

class _Workflow extends StatelessWidget {
  const _Workflow({required this.state, required this.wide});
  final WorkspaceState state;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final running = state.ytPhase == YtRunPhase.running;
    final failed = state.ytPhase == YtRunPhase.failed;

    final topicCards = [
      for (final t in state.topics)
        _StageCard(
          eyebrow: 'TOPIC BRIEF',
          title: t.title,
          meta: t.meta,
          pill: StatusPill(t.status),
        ),
    ];
    final scriptCards = [
      for (final t in state.scripts)
        _StageCard(
          eyebrow: 'SCRIPT V2',
          title: t.title,
          meta: t.meta,
          pill: StatusPill(t.status, tone: PillTone.amber),
        ),
    ];
    final productionCards = [
      if (running)
        _StageCard(
          eyebrow: 'PREVIEW V2 / SIMULATION',
          title: 'From prompt to pipeline',
          meta: 'Assembling preview · ${state.ytProgress.round()}%',
          pill: const StatusPill('Simulating', tone: PillTone.blue),
          tone: _CardTone.blue,
        )
      else if (failed)
        _StageCard(
          eyebrow: 'PREVIEW V2 / SIMULATION',
          title: 'From prompt to pipeline',
          meta: 'Retry attempt · Previous v1 retained',
          pill: const StatusPill('Simulation failed', tone: PillTone.red),
          tone: _CardTone.red,
        ),
    ];
    final approvalCards = [
      _StageCard(
        eyebrow: 'VIDEO ${state.videoVersion.toUpperCase()}',
        title: 'From prompt to pipeline',
        meta: 'Video · ${state.videoVersion == 'v2' ? '06:31' : '06:24'} · Revath',
        pill: state.videoApproved
            ? const StatusPill('Approved', tone: PillTone.green)
            : const StatusPill('Awaiting approval', tone: PillTone.amber),
        tone: state.videoApproved ? _CardTone.normal : _CardTone.blue,
      ),
    ];

    final columns = [
      ('01 / Topic research', topicCards, null),
      ('02 / Script', scriptCards, null),
      (
        '03 / Production',
        productionCards,
        'Nothing in production. Approved scripts move here.'
      ),
      ('04 / Approval', approvalCards, null),
    ];

    final total = state.videoCount;
    final header = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runAlignment: WrapAlignment.start,
      spacing: 12,
      runSpacing: 8,
      children: [
        Text('Production workflow',
            style: AppText.sans(14, height: 1.3, weight: FontWeight.w600)),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text(
              '$total sample items${failed ? ' · 1 simulated retry' : ''}',
              style: AppText.sans(11, color: AppColors.muted)),
          const SizedBox(width: 10),
          StatusPill(wide ? 'Demo · Execution disabled' : 'Demo'),
        ]),
      ],
    );

    Widget column((String, List<Widget>, String?) c) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(c.$1, style: AppText.sans(11, height: 1.2)),
                MonoLabel('${c.$2.length}', size: 9),
              ],
            ),
            const SizedBox(height: 10),
            if (c.$2.isEmpty)
              _EmptyStage(c.$3 ?? '')
            else
              for (final w in c.$2) ...[w, const SizedBox(height: 10)],
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: double.infinity, child: header),
        const SizedBox(height: 16),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < columns.length; i++) ...[
                if (i > 0) const SizedBox(width: 14),
                Expanded(child: column(columns[i])),
              ],
            ],
          )
        else
          for (final c in columns) ...[column(c), const SizedBox(height: 10)],
      ],
    );
  }
}

enum _CardTone { normal, blue, red }

class _StageCard extends StatelessWidget {
  const _StageCard({
    required this.eyebrow,
    required this.title,
    required this.meta,
    required this.pill,
    this.tone = _CardTone.normal,
  });

  final String eyebrow, title, meta;
  final Widget pill;
  final _CardTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, border, eyebrowColor) = switch (tone) {
      _CardTone.normal => (AppColors.surface, AppColors.border, AppColors.muted),
      _CardTone.blue => (AppColors.accentTint, AppColors.accent, AppColors.accent),
      _CardTone.red => (AppColors.errorBg, AppColors.errorBorder, AppColors.errorText),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MonoLabel(eyebrow, color: eyebrowColor, size: 8),
          const SizedBox(height: 10),
          Text(title, style: AppText.sans(12, height: 1.4, weight: FontWeight.w500)),
          const SizedBox(height: 8),
          Text(meta,
              style: AppText.sans(10, color: AppColors.muted, height: 1.4)),
          const SizedBox(height: 12),
          pill,
        ],
      ),
    );
  }
}

class _EmptyStage extends StatelessWidget {
  const _EmptyStage(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.movie_creation_outlined,
              size: 16, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(text.isEmpty ? 'Nothing here yet.' : text,
              style: AppText.sans(10, color: AppColors.muted, height: 1.6)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ run card

class _RunCard extends StatelessWidget {
  const _RunCard({required this.state});
  final WorkspaceState state;

  @override
  Widget build(BuildContext context) {
    final phase = state.ytPhase;
    final failed = phase == YtRunPhase.failed;
    final running = phase == YtRunPhase.running;
    final done = phase == YtRunPhase.succeeded;

    final steps = <(String, String, IconData, Color)>[
      ('Research & sources', 'Complete · 4 sample references', Icons.check,
          AppColors.greenText),
      ('Script & captions', 'Complete · Prepared sample artifacts', Icons.check,
          AppColors.greenText),
      if (done)
        ('Assemble preview v2', 'Complete · Fallback visual used', Icons.check,
            AppColors.greenText)
      else if (failed)
        ('Assemble preview v2', 'Stopped at 62% · Missing demo visual',
            Icons.error_outline, AppColors.errorText)
      else
        ('Assemble preview v2', 'In progress · ${state.ytProgress.round()}%',
            Icons.autorenew, AppColors.accent),
      (
        'Owner review',
        done ? 'Ready for you · Preview v2' : 'Not started for v2 · Previous v1 still in review',
        Icons.info_outline,
        AppColors.muted
      ),
    ];

    return WsCard(
      padding: const EdgeInsets.all(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              MonoLabel('SIMULATED RUN / YOUTUBE',
                  color: failed ? AppColors.errorText : AppColors.accent),
              StatusPill(
                failed ? 'Needs attention' : done ? 'Complete' : 'Demo running',
                tone: failed
                    ? PillTone.amber
                    : done
                        ? PillTone.green
                        : PillTone.blue,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Semantics(
            header: true,
            child: Text(
              failed
                  ? 'The preview couldn’t be assembled.'
                  : done
                      ? 'Preview v2 is ready.'
                      : 'Assembling your preview.',
              style: AppText.serif(36, height: 1.1),
            ),
          ),
          const SizedBox(height: 10),
          Text('From prompt to pipeline · Preview v2 · Demo studio',
              style: AppText.sans(11, color: AppColors.muted)),
          const SizedBox(height: 16),
          if (failed)
            InfoBar(
              'Stage 03 / Production · Assemble preview failed. The sample visual “pipeline-overview.svg” is missing from the demo asset manifest.',
              icon: Icons.error_outline,
              bg: AppColors.errorBg,
              fg: AppColors.errorText,
            ),
          if (running) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: state.ytProgress / 100,
                minHeight: 4,
                color: AppColors.accent,
                backgroundColor: AppColors.border,
              ),
            ),
          ],
          if (done)
            const InfoBar(
              'Retry used the fallback sample visual. Preview v2 is now in the approval queue.',
              bg: AppColors.greenBg,
              fg: AppColors.greenText,
            ),
          const SizedBox(height: 14),
          Text(
            'This is an illustrative simulation, not a real render. No render service or connected channel was used. Your previous sample preview and prepared materials are unchanged.',
            style: AppText.sans(11, color: AppColors.muted, height: 1.6),
          ),
          const SizedBox(height: 10),
          for (final st in steps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(st.$3, size: 16, color: st.$4),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(st.$1, style: AppText.sans(12, height: 1.3)),
                        const SizedBox(height: 2),
                        Text(st.$2,
                            style: AppText.sans(10,
                                color: AppColors.muted, height: 1.3)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (failed) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Pick up from the failed stage.',
                      style: AppText.sans(11, height: 1.3, weight: FontWeight.w600)),
                  const SizedBox(height: 5),
                  Text(
                    'Retry uses the fallback sample visual and resumes preview assembly. It does not repeat research or change the script.',
                    style: AppText.sans(10, color: AppColors.muted, height: 1.6),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Wrap(spacing: 10, runSpacing: 10, children: [
              WsButton('Retry simulation',
                  primary: true, onPressed: state.retryYtRun),
              WsButton('View error details', onPressed: () => _errorDetails(context)),
            ]),
            const SizedBox(height: 12),
            MonoLabel('DEMO-YT-019 · 19 OCT 2026 · 10:48 · ASSET_NOT_FOUND', size: 9),
          ],
          if (done || running) ...[
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: WsButton(running ? 'Running…' : 'Dismiss',
                  onPressed: running ? null : state.dismissYtRun),
            ),
          ],
        ],
      ),
    );
  }

  void _errorDetails(BuildContext context) {
    showWsDialog<void>(
      context,
      (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const DialogHeader('ERROR DETAILS / DEMO', 'ASSET_NOT_FOUND'),
          const SizedBox(height: 14),
          Text(
            'Stage 03 / Production tried to load “pipeline-overview.svg”, which is not in the demo asset manifest.\n\nThis is a scripted failure used to show the recovery flow. Nothing was rendered or uploaded.',
            style: AppText.sans(12, color: AppColors.muted, height: 1.7),
          ),
          const SizedBox(height: 18),
          Align(
            alignment: Alignment.centerRight,
            child: WsButton('Close', onPressed: () => Navigator.of(ctx).pop()),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ approval queue

class _ApprovalQueue extends StatelessWidget {
  const _ApprovalQueue({
    required this.state,
    required this.reviewed,
    required this.onReviewed,
  });

  final WorkspaceState state;
  final bool reviewed;
  final ValueChanged<bool> onReviewed;

  @override
  Widget build(BuildContext context) {
    final approved = state.videoApproved;
    final running = state.ytPhase == YtRunPhase.running;

    return WsCard(
      padding: const EdgeInsets.all(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Approval queue',
                  style: AppText.sans(14, height: 1.3, weight: FontWeight.w600)),
              approved
                  ? const StatusPill('Approved', tone: PillTone.green)
                  : state.ytPhase == YtRunPhase.idle
                      ? Text('1 video needs your review',
                          style: AppText.sans(11, color: AppColors.muted))
                      : StatusPill(
                          'Video ${state.videoVersion} · Awaiting approval',
                          tone: PillTone.amber),
            ],
          ),
          const SizedBox(height: 18),
          const _VideoMock(),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text('From prompt to pipeline',
                    style: AppText.serif(30, height: 1.1)),
              ),
              StatusPill('Video ${state.videoVersion}'),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Demo studio · 1920 × 1080 · English · Prepared 19 Oct 2026 (sample)',
            style: AppText.sans(10, color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          Text(
            'An illustrative introduction to agent workflows: define an objective, add tools, set boundaries and keep a human review step.',
            style: AppText.sans(12, color: AppColors.muted, height: 1.65),
          ),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Chip('Read script ↗', () => _sample(context, 'Script', _scriptText)),
            _Chip('View captions ↗',
                () => _sample(context, 'Captions', _captionsText)),
            _Chip('Sources (4) ↗',
                () => _sample(context, 'Sources', _sourcesText)),
          ]),
          const SizedBox(height: 18),
          const Divider(color: AppColors.border, height: 1),
          const SizedBox(height: 14),
          if (approved) ...[
            const InfoBar(
              'Approved. This sample moved to the ready queue. Nothing was uploaded or published.',
              bg: AppColors.greenBg,
              fg: AppColors.greenText,
            ),
            const SizedBox(height: 14),
            WsButton('Undo approval', onPressed: state.requestVideoChanges),
          ] else ...[
            WsCheckbox(
              value: reviewed,
              label: 'I have reviewed the script, sources and final video.',
              onChanged: onReviewed,
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 10, children: [
              WsButton('Approve video',
                  icon: Icons.check,
                  primary: true,
                  onPressed: reviewed && !running
                      ? () {
                          state.approveVideo();
                        }
                      : null),
              WsButton('Request changes',
                  icon: Icons.chat_bubble_outline, onPressed: () {
                state.requestVideoChanges();
                demoSnack(context, 'Changes requested. The script moved back to revisions.');
              }),
              if (state.ytPhase == YtRunPhase.idle ||
                  state.ytPhase == YtRunPhase.succeeded)
                WsButton('Simulate new preview',
                    icon: Icons.play_arrow, onPressed: state.startYtRun),
            ]),
          ],
          const SizedBox(height: 12),
          Text(
            'Approval moves this sample to the ready queue. Uploading and publishing remain disabled in demo mode.',
            style: AppText.sans(10, color: AppColors.muted, height: 1.5),
          ),
        ],
      ),
    );
  }

  static const _scriptText =
      'INTENT — Start with the objective. What should the agent accomplish, and for whom?\n\nAGENT — Give it tools and boundaries. Decide what it may do alone and what it must ask about.\n\nREVIEW — Keep a person in the loop for anything that matters.';
  static const _captionsText =
      '00:00  What does it take to turn a prompt into a pipeline?\n00:08  Start with intent: say what you want, and why.\n00:21  Then the agent: tools, limits and handoffs.\n00:42  Finally, review. Agents do the groundwork. You make the call.';
  static const _sourcesText =
      '1. Agent design patterns (sample)\n2. Human-in-the-loop review guideline (sample)\n3. Tool-use safety note (sample)\n4. Evaluation checklist (sample)';

  void _sample(BuildContext context, String title, String body) {
    showWsDialog<void>(
      context,
      (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DialogHeader('$title / SAMPLE CONTENT'.toUpperCase(), title),
          const SizedBox(height: 14),
          Text(body, style: AppText.sans(12, color: AppColors.muted, height: 1.8)),
          const SizedBox(height: 18),
          Align(
            alignment: Alignment.centerRight,
            child: WsButton('Close', onPressed: () => Navigator.of(ctx).pop()),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Text(label, style: AppText.sans(11, height: 1.1)),
        ),
      ),
    );
  }
}

class _VideoMock extends StatelessWidget {
  const _VideoMock();

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        padding: EdgeInsets.all(wide ? 24 : 14),
        decoration: BoxDecoration(
          color: AppColors.dark,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                MonoLabel('AI SYSTEMS / SAMPLE VIDEO',
                    color: AppColors.darkMuted, size: 8),
                MonoLabel('STUDY 01', color: AppColors.darkMuted, size: 8),
              ],
            ),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('From prompt\nto pipeline.',
                            style: AppText.serif(wide ? 54 : 30,
                                color: AppColors.background, height: 1.05)),
                      ),
                    ),
                  ),
                  if (wide)
                    Expanded(
                      flex: 2,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          _Step('01  INTENT', false),
                          SizedBox(height: 10),
                          _Step('02  AGENT', true),
                          SizedBox(height: 10),
                          _Step('03  REVIEW ✓', false),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Row(
              children: [
                InkWell(
                  onTap: () => demoSnack(context,
                      'Playback is not available in the demo. This is a static preview.'),
                  child: const Icon(Icons.play_arrow_outlined,
                      size: 22, color: AppColors.background),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(height: 2, color: AppColors.darkBorder),
                ),
                const SizedBox(width: 12),
                MonoLabel('00:08 / 06:24', color: AppColors.darkMuted, size: 8),
                const SizedBox(width: 12),
                const Icon(Icons.fullscreen,
                    size: 18, color: AppColors.background),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.label, this.active);
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: active ? AppColors.accent : Colors.transparent,
        border: Border.all(
            color: active ? AppColors.accent : AppColors.darkBorder),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(label,
          style: AppText.mono(9, color: AppColors.background, height: 1.2)),
    );
  }
}
