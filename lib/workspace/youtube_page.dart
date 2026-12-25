import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/video_production.dart';
import '../data/video_production_client.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import 'workspace_shell.dart';
import 'ws_widgets.dart';

class YoutubePage extends StatefulWidget {
  const YoutubePage({super.key, VideoProductionService? service})
    : service = service ?? const _UnavailableVideoService();
  final VideoProductionService service;

  @override
  State<YoutubePage> createState() => _YoutubePageState();
}

class _YoutubePageState extends State<YoutubePage> {
  final _prompt = TextEditingController();
  final _scenePlan = TextEditingController();
  VideoFormat _format = VideoFormat.short;
  List<VideoReference> _references = const [];
  List<VideoJob> _jobs = const [];
  Map<String, VideoJobDetail> _details = const {};
  Map<String, List<VideoJobEvent>> _histories = const {};
  VideoAgentHealth? _health;
  String? _error;
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _prompt.dispose();
    _scenePlan.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!widget.service.configured) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Video service is not configured.';
        });
      }
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final health = await widget.service.health();
      final jobs = await widget.service.listJobs();
      final details = <String, VideoJobDetail>{};
      final histories = <String, List<VideoJobEvent>>{};
      for (final job in jobs) {
        details[job.id] = await widget.service.jobDetail(job.id);
        histories[job.id] = await widget.service.history(job.id);
      }
      if (mounted) {
        setState(() {
          _health = health;
          _jobs = jobs;
          _details = details;
          _histories = histories;
          _loading = false;
        });
      }
    } on VideoProductionException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _chooseReferences() async {
    final picked = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
    );
    if (picked == null) return;
    setState(() {
      _references = picked.files
          .where((file) => file.bytes != null)
          .map(
            (file) => VideoReference(
              name: file.name,
              bytes: file.bytes!,
              contentType: _contentType(file.extension),
            ),
          )
          .toList();
    });
  }

  String _contentType(String? extension) => switch (extension?.toLowerCase()) {
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'mp4' => 'video/mp4',
    'mov' => 'video/quicktime',
    _ => 'application/octet-stream',
  };

  Future<void> _create() async {
    final prompt = _prompt.text.trim();
    if (prompt.isEmpty) return;
    setState(() => _submitting = true);
    try {
      final job = await widget.service.createJob(
        prompt: prompt,
        format: _format,
        references: _references,
      );
      if (!mounted) return;
      setState(() {
        _prompt.clear();
        _references = const [];
        _jobs = [job, ..._jobs];
        _submitting = false;
      });
      if (_format == VideoFormat.long) {
        _scenePlan.text = job.scenePlan ?? '[]';
      }
      await _refresh();
    } on VideoProductionException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _submitting = false;
        });
      }
    }
  }

  Future<void> _saveAndStart(VideoJob job) async {
    final plan = _scenePlan.text.trim();
    if (plan.isEmpty) return;
    setState(() => _submitting = true);
    try {
      await widget.service.updateScenePlan(job.id, plan);
      await widget.service.start(job.id);
      if (mounted) setState(() => _submitting = false);
      await _refresh();
    } on VideoProductionException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _submitting = false;
        });
      }
    }
  }

  Future<void> _review(
    VideoJob job,
    VideoReviewAction action,
    String? comment,
  ) async {
    setState(() => _submitting = true);
    try {
      await widget.service.review(job.id, action, comment);
      if (mounted) setState(() => _submitting = false);
      await _refresh();
    } on VideoProductionException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    return WorkspaceShell(
      route: Routes.youtube,
      crumb: 'Video production',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            wide: wide,
            eyebrow: 'AGENT / LOCAL VIDEO',
            title: 'Video production',
            subtitle:
                'Local LTX jobs stay queued, durable and reviewable. Telegram only notifies you.',
            action: WsButton(
              'Refresh',
              icon: Icons.refresh,
              onPressed: _loading ? null : _refresh,
            ),
          ),
          const SizedBox(height: 24),
          if (_error != null)
            InfoBar(
              _error!,
              icon: Icons.error_outline,
              bg: AppColors.errorBg,
              fg: AppColors.errorText,
            )
          else if (_loading)
            const InfoBar('Checking the authenticated local video service…')
          else
            _ConnectionCard(health: _health!),
          const SizedBox(height: 20),
          SplitLayout(
            wide: wide,
            main: _CreateJobCard(
              prompt: _prompt,
              format: _format,
              references: _references,
              submitting: _submitting || _loading || _error != null,
              onFormat: (format) => setState(() => _format = format),
              onReferences: _chooseReferences,
              onCreate: _create,
            ),
            side: const ApprovalNote(),
          ),
          const SizedBox(height: 24),
          Text(
            'Persisted job history',
            style: AppText.sans(14, height: 1.3, weight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          if (!_loading && _error == null && _jobs.isEmpty)
            const _EmptyJobs()
          else
            for (final job in _jobs) ...[
              _JobCard(
                job: job,
                detail: _details[job.id],
                history: _histories[job.id] ?? const [],
                scenePlan: _scenePlan,
                busy: _submitting,
                service: widget.service,
                onStart: _saveAndStart,
                onReview: _review,
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({required this.health});
  final VideoAgentHealth health;

  @override
  Widget build(BuildContext context) => WsCard(
    child: Row(
      children: [
        Icon(
          health.ready ? Icons.verified_outlined : Icons.error_outline,
          color: health.ready ? AppColors.greenText : AppColors.errorText,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                health.ready
                    ? 'Authenticated local service ready'
                    : 'Service is not ready',
                style: AppText.sans(13, weight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                health.rendererAvailable
                    ? 'Renderer availability was reported by the service.'
                    : 'Renderer is currently unavailable. Jobs remain truthful and durable.',
                style: AppText.sans(11, color: AppColors.muted, height: 1.4),
              ),
            ],
          ),
        ),
        StatusPill(
          health.ready ? 'Ready' : 'Unavailable',
          tone: health.ready ? PillTone.green : PillTone.red,
        ),
      ],
    ),
  );
}

class _CreateJobCard extends StatelessWidget {
  const _CreateJobCard({
    required this.prompt,
    required this.format,
    required this.references,
    required this.submitting,
    required this.onFormat,
    required this.onReferences,
    required this.onCreate,
  });
  final TextEditingController prompt;
  final VideoFormat format;
  final List<VideoReference> references;
  final bool submitting;
  final ValueChanged<VideoFormat> onFormat;
  final VoidCallback onReferences;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => TitledCard(
    title: 'Create a local video job',
    trailing: const MonoLabel('ONE ACTIVE JOB'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FieldLabel('Prompt *'),
        Semantics(
          label: 'Video prompt',
          textField: true,
          child: TextField(
            controller: prompt,
            maxLines: 3,
            decoration: wsInput(
              hint: 'Describe the video, context and desired outcome.',
            ),
          ),
        ),
        const SizedBox(height: 14),
        const FieldLabel('Format'),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Short'),
              selected: format == VideoFormat.short,
              onSelected: submitting
                  ? null
                  : (_) => onFormat(VideoFormat.short),
            ),
            ChoiceChip(
              label: const Text('Long form'),
              selected: format == VideoFormat.long,
              onSelected: submitting ? null : (_) => onFormat(VideoFormat.long),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WsButton(
              'Add reference media',
              icon: Icons.attach_file,
              onPressed: submitting ? null : onReferences,
            ),
            Text(
              references.isEmpty
                  ? 'Optional images or videos'
                  : '${references.length} reference file${references.length == 1 ? '' : 's'} selected',
              style: AppText.sans(11, color: AppColors.muted),
            ),
          ],
        ),
        const SizedBox(height: 18),
        WsButton(
          format == VideoFormat.short
              ? 'Create short'
              : 'Create long-form plan',
          primary: true,
          icon: Icons.add,
          onPressed: submitting ? null : onCreate,
        ),
      ],
    ),
  );
}

class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.job,
    required this.detail,
    required this.history,
    required this.scenePlan,
    required this.busy,
    required this.service,
    required this.onStart,
    required this.onReview,
  });
  final VideoJob job;
  final VideoJobDetail? detail;
  final List<VideoJobEvent> history;
  final TextEditingController scenePlan;
  final bool busy;
  final VideoProductionService service;
  final Future<void> Function(VideoJob) onStart;
  final Future<void> Function(VideoJob, VideoReviewAction, String?) onReview;

  @override
  Widget build(BuildContext context) {
    final reviewable = job.status == VideoJobStatus.awaitingReview;
    final editablePlan =
        job.format == VideoFormat.long && job.status == VideoJobStatus.queued;
    if (editablePlan && scenePlan.text.isEmpty) {
      scenePlan.text = job.scenePlan ?? '[]';
    }
    return WsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(job.prompt, style: AppText.serif(22, height: 1.1)),
              ),
              StatusPill(job.statusLabel, tone: _tone(job.status)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${job.format.name} · Stage: ${job.stage} · Updated ${job.updatedAt.toLocal()}',
            style: AppText.sans(11, color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          Text(
            'Persisted stage: ${job.stage}. No percentage is inferred by the workspace.',
            style: AppText.sans(11, color: AppColors.muted, height: 1.4),
          ),
          if (editablePlan) ...[
            const SizedBox(height: 14),
            const FieldLabel('Scene plan'),
            Semantics(
              label: 'Scene plan',
              textField: true,
              child: TextField(
                controller: scenePlan,
                maxLines: 4,
                decoration: wsInput(hint: '["Scene one", "Scene two"]'),
              ),
            ),
            const SizedBox(height: 12),
            WsButton(
              'Save plan and start',
              primary: true,
              onPressed: busy ? null : () => onStart(job),
            ),
          ],
          if (detail != null) ...[
            const SizedBox(height: 14),
            const FieldLabel('Authenticated review media'),
            if (detail!.outputAvailable)
              WsButton(
                'Open generated output',
                icon: Icons.play_circle_outline,
                onPressed: () => launchUrl(service.outputUri(job.id)),
              )
            else
              Text(
                'No generated output is available for this persisted stage.',
                style: AppText.sans(11, color: AppColors.muted),
              ),
            if (detail!.assets.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final asset in detail!.assets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: WsButton(
                    'Open reference: ${asset.originalName}',
                    icon: Icons.image_outlined,
                    onPressed: () => launchUrl(service.assetUri(asset.id)),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            const FieldLabel('Immutable history'),
            if (history.isEmpty)
              Text(
                'No persisted events are available.',
                style: AppText.sans(11, color: AppColors.muted),
              )
            else
              for (final event in history)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(
                    event.comment == null || event.comment!.isEmpty
                        ? '${event.createdAt.toLocal()} · ${event.kind}'
                        : '${event.createdAt.toLocal()} · ${event.kind}: ${event.comment}',
                    style: AppText.sans(11, color: AppColors.muted),
                  ),
                ),
          ],
          if (reviewable && detail != null) ...[
            const SizedBox(height: 14),
            const InfoBar(
              'Review assets are served only through the authenticated local service. Approve, deny, or manually retry with a recorded comment.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                WsButton(
                  'Approve',
                  primary: true,
                  icon: Icons.check,
                  onPressed: busy
                      ? null
                      : () => _reviewDialog(
                          context,
                          job,
                          VideoReviewAction.approve,
                          onReview,
                        ),
                ),
                WsButton(
                  'Deny',
                  icon: Icons.close,
                  onPressed: busy
                      ? null
                      : () => _reviewDialog(
                          context,
                          job,
                          VideoReviewAction.deny,
                          onReview,
                        ),
                ),
                WsButton(
                  'Manual retry',
                  icon: Icons.refresh,
                  onPressed: busy
                      ? null
                      : () => _reviewDialog(
                          context,
                          job,
                          VideoReviewAction.retry,
                          onReview,
                        ),
                ),
              ],
            ),
          ],
          if (job.status == VideoJobStatus.approved) ...[
            const SizedBox(height: 14),
            const InfoBar(
              'Manual publish package ready. Explicit approval was recorded; no upload or publish has occurred.',
              bg: AppColors.greenBg,
              fg: AppColors.greenText,
            ),
            const SizedBox(height: 10),
            const Text(
              'YouTube delivery is unavailable until the service reports an owner-configured OAuth client.',
            ),
          ],
        ],
      ),
    );
  }

  PillTone _tone(VideoJobStatus status) => switch (status) {
    VideoJobStatus.approved => PillTone.green,
    VideoJobStatus.awaitingReview => PillTone.amber,
    VideoJobStatus.failed => PillTone.red,
    VideoJobStatus.generating => PillTone.blue,
    _ => PillTone.neutral,
  };

  void _reviewDialog(
    BuildContext context,
    VideoJob job,
    VideoReviewAction action,
    Future<void> Function(VideoJob, VideoReviewAction, String?) callback,
  ) {
    final comment = TextEditingController();
    final requiresComment = action != VideoReviewAction.approve;
    final label = switch (action) {
      VideoReviewAction.approve => 'Confirm approval',
      VideoReviewAction.deny => 'Confirm denial',
      VideoReviewAction.retry => 'Confirm manual retry',
    };
    showWsDialog<void>(
      context,
      (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DialogHeader(
              'OWNER REVIEW',
              label,
              subtitle: requiresComment
                  ? 'A comment is required and becomes part of the durable review history.'
                  : 'Approval only prepares the manual-publish package.',
            ),
            const SizedBox(height: 16),
            if (requiresComment)
              Semantics(
                label: 'Review comment',
                textField: true,
                child: TextField(
                  controller: comment,
                  maxLines: 3,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: wsInput(hint: 'Explain the decision.'),
                ),
              ),
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerRight,
              child: WsButton(
                label,
                primary: true,
                onPressed: !requiresComment || comment.text.trim().isNotEmpty
                    ? () async {
                        Navigator.of(dialogContext).pop();
                        await callback(job, action, comment.text.trim());
                      }
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyJobs extends StatelessWidget {
  const _EmptyJobs();
  @override
  Widget build(BuildContext context) => const WsCard(
    child: Text(
      'No persisted video jobs yet. Create a short or prepare a long-form scene plan.',
    ),
  );
}

class _UnavailableVideoService implements VideoProductionService {
  const _UnavailableVideoService();
  @override
  bool get configured => HttpVideoProductionClient().configured;
  VideoProductionService get _client => HttpVideoProductionClient();
  @override
  Future<VideoAgentHealth> health() => _client.health();
  @override
  Future<List<VideoJob>> listJobs() => _client.listJobs();
  @override
  Future<VideoJobDetail> jobDetail(String id) => _client.jobDetail(id);
  @override
  Future<List<VideoJobEvent>> history(String id) => _client.history(id);
  @override
  Uri outputUri(String id) => _client.outputUri(id);
  @override
  Uri assetUri(String id) => _client.assetUri(id);
  @override
  Future<VideoJob> createJob({
    required String prompt,
    required VideoFormat format,
    List<VideoReference> references = const [],
  }) =>
      _client.createJob(prompt: prompt, format: format, references: references);
  @override
  Future<VideoJob> updateScenePlan(String id, String scenePlan) =>
      _client.updateScenePlan(id, scenePlan);
  @override
  Future<VideoJob> start(String id) => _client.start(id);
  @override
  Future<VideoJob> review(
    String id,
    VideoReviewAction action,
    String? comment,
  ) => _client.review(id, action, comment);
  @override
  Future<VideoDelivery> deliver(String id, {String visibility = 'private'}) =>
      _client.deliver(id, visibility: visibility);
}
