import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_site/data/video_production.dart';
import 'package:personal_site/data/video_production_client.dart';
import 'package:personal_site/state/workspace_state.dart';
import 'package:personal_site/workspace/youtube_page.dart';
import 'package:personal_site/workspace/ws_widgets.dart';

class FakeVideoService implements VideoProductionService {
  FakeVideoService({
    this.configured = true,
    this.failHealth = false,
    List<VideoJob>? jobs,
  }) : _jobs = jobs ?? [];

  @override
  final bool configured;
  final bool failHealth;
  final List<VideoJob> _jobs;
  int refreshes = 0;
  String? lastReviewComment;

  @override
  Future<VideoAgentHealth> health() async {
    if (failHealth) {
      throw const VideoProductionException(
        'Could not reach the video production service.',
      );
    }
    return const VideoAgentHealth(
      ready: true,
      rendererAvailable: true,
      youtubeOAuthConfigured: false,
    );
  }

  @override
  Future<List<VideoJob>> listJobs() async {
    refreshes++;
    return List.of(_jobs);
  }

  @override
  Future<VideoJobDetail> jobDetail(String id) async {
    final job = _jobs.firstWhere((value) => value.id == id);
    return VideoJobDetail(job: job, assets: const [], outputAvailable: false);
  }

  @override
  Future<List<VideoJobEvent>> history(String id) async => [
    VideoJobEvent(
      kind: 'created',
      comment: 'Initial review context',
      createdAt: DateTime(2026, 10, 19),
    ),
  ];

  @override
  Uri outputUri(String id) => Uri.parse('https://video.example/output/$id');

  @override
  Uri assetUri(String id) => Uri.parse('https://video.example/assets/$id');

  @override
  Future<VideoJob> createJob({
    required String prompt,
    required VideoFormat format,
    List<VideoReference> references = const [],
  }) async {
    final job = sampleJob(
      format: format,
      prompt: prompt,
      status: VideoJobStatus.queued,
    );
    _jobs.insert(0, job);
    return job;
  }

  @override
  Future<VideoJob> updateScenePlan(String id, String scenePlan) async {
    final job = sampleJob(
      id: id,
      format: VideoFormat.long,
      prompt: 'Long form',
      scenePlan: scenePlan,
    );
    _replace(job);
    return job;
  }

  @override
  Future<VideoJob> start(String id) async {
    final job = sampleJob(
      id: id,
      format: VideoFormat.long,
      prompt: 'Long form',
      status: VideoJobStatus.generating,
    );
    _replace(job);
    return job;
  }

  @override
  Future<VideoJob> review(
    String id,
    VideoReviewAction action,
    String? comment,
  ) async {
    lastReviewComment = comment;
    final status = action == VideoReviewAction.approve
        ? VideoJobStatus.approved
        : VideoJobStatus.queued;
    final job = sampleJob(
      id: id,
      format: VideoFormat.long,
      prompt: 'Long form',
      status: status,
    );
    _replace(job);
    return job;
  }

  @override
  Future<VideoDelivery> deliver(
    String id, {
    String visibility = 'private',
  }) async => const VideoDelivery(mode: 'manual_package');

  void _replace(VideoJob updated) {
    final index = _jobs.indexWhere((job) => job.id == updated.id);
    if (index >= 0) _jobs[index] = updated;
  }
}

VideoJob sampleJob({
  String id = '11111111-1111-4111-8111-111111111111',
  VideoFormat format = VideoFormat.long,
  String prompt = 'Explain local video workflows',
  VideoJobStatus status = VideoJobStatus.awaitingReview,
  String? scenePlan = '["Opening", "Workflow"]',
}) => VideoJob(
  id: id,
  prompt: prompt,
  format: format,
  status: status,
  stage: status == VideoJobStatus.approved ? 'complete' : 'review',
  scenePlan: scenePlan,
  retryCount: 0,
  createdAt: DateTime.parse('2026-10-19T10:42:00Z'),
  updatedAt: DateTime.parse('2026-10-19T10:45:00Z'),
);

Widget page(FakeVideoService service) => MaterialApp(
  home: WorkspaceScope(
    state: WorkspaceState(),
    child: YoutubePage(service: service),
  ),
);

void main() {
  testWidgets('shows an unconfigured service state', (tester) async {
    await tester.pumpWidget(page(FakeVideoService(configured: false)));
    await tester.pumpAndSettle();
    expect(find.text('Video service is not configured.'), findsOneWidget);
  });

  testWidgets('creates short and edits then starts long-form jobs', (
    tester,
  ) async {
    final service = FakeVideoService();
    await tester.pumpWidget(page(service));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.bySemanticsLabel('Video prompt'),
      'A new short',
    );
    await tester.ensureVisible(find.text('Create short'));
    await tester.tap(find.text('Create short'));
    await tester.pumpAndSettle();
    expect(find.text('A new short'), findsOneWidget);

    await tester.ensureVisible(find.text('Long form'));
    await tester.tap(find.text('Long form'));
    await tester.enterText(
      find.bySemanticsLabel('Video prompt'),
      'A new long video',
    );
    await tester.ensureVisible(find.text('Create long-form plan'));
    await tester.tap(find.text('Create long-form plan'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.bySemanticsLabel('Scene plan'),
      '["First scene"]',
    );
    await tester.ensureVisible(find.text('Save plan and start'));
    await tester.tap(find.text('Save plan and start'));
    await tester.pumpAndSettle();
    expect(service.refreshes, greaterThan(1));
    expect(find.textContaining('generating'), findsWidgets);
  });

  testWidgets(
    'requires comments before deny or manual retry and shows manual package after approval',
    (tester) async {
      final service = FakeVideoService(jobs: [sampleJob()]);
      await tester.pumpWidget(page(service));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Deny'));
      await tester.tap(find.text('Deny'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<WsButton>(find.widgetWithText(WsButton, 'Confirm denial'))
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byType(EditableText).last,
        'Please revise the opening.',
      );
      await tester.pump();
      expect(
        tester
            .widget<WsButton>(find.widgetWithText(WsButton, 'Confirm denial'))
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.widgetWithText(WsButton, 'Confirm denial'));
      await tester.pumpAndSettle();
      expect(service.lastReviewComment, 'Please revise the opening.');

      service._jobs[0] = sampleJob();
      await tester.ensureVisible(find.text('Refresh'));
      await tester.tap(find.text('Refresh'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Approve'));
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(WsButton, 'Confirm approval'));
      await tester.pumpAndSettle();
      expect(service._jobs.single.status, VideoJobStatus.approved);
      expect(
        find.textContaining('Manual publish package ready'),
        findsOneWidget,
      );
      expect(find.text('Deliver to YouTube'), findsNothing);
    },
  );
}
