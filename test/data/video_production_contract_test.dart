import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:personal_site/data/video_production.dart';

Map<String, dynamic> contractJob() {
  final fixture = File(
    'test/fixtures/video_agent_contract.json',
  ).readAsStringSync();
  return (jsonDecode(fixture) as Map<String, dynamic>)['job']
      as Map<String, dynamic>;
}

void main() {
  test('parses the shared job and event response contract', () {
    final fixture =
        jsonDecode(
              File(
                'test/fixtures/video_agent_contract.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final job = VideoJob.fromJson(fixture['job'] as Map<String, dynamic>);
    final event = VideoJobEvent.fromJson(
      fixture['event'] as Map<String, dynamic>,
    );
    final health = VideoAgentHealth.fromJson(
      fixture['health'] as Map<String, dynamic>,
    );

    expect(job.format, VideoFormat.long);
    expect(job.status, VideoJobStatus.awaitingReview);
    expect(job.scenePlan, contains('Open with context'));
    expect(event.kind, 'awaiting_review');
    expect(health.ready, isTrue);
    expect(health.youtubeOAuthConfigured, isFalse);
  });

  test('rejects incomplete job responses', () {
    expect(
      () => VideoJob.fromJson(const {'id': 'only-id'}),
      throwsFormatException,
    );
  });
}
