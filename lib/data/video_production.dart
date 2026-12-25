library;

enum VideoFormat { short, long }

enum VideoJobStatus {
  queued,
  generating,
  awaitingReview,
  approved,
  failed,
  cancelled,
}

enum VideoReviewAction { approve, deny, retry }

VideoFormat _format(String value) => switch (value) {
  'short' => VideoFormat.short,
  'long' => VideoFormat.long,
  _ => throw const FormatException('Unexpected video format.'),
};

VideoJobStatus _status(String value) => switch (value) {
  'queued' => VideoJobStatus.queued,
  'generating' => VideoJobStatus.generating,
  'awaiting_review' => VideoJobStatus.awaitingReview,
  'approved' => VideoJobStatus.approved,
  'failed' => VideoJobStatus.failed,
  'cancelled' => VideoJobStatus.cancelled,
  _ => throw const FormatException('Unexpected video job status.'),
};

String _required(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) throw FormatException('Missing $key.');
  return value;
}

class VideoJob {
  const VideoJob({
    required this.id,
    required this.prompt,
    required this.format,
    required this.status,
    required this.stage,
    required this.scenePlan,
    required this.retryCount,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String prompt;
  final VideoFormat format;
  final VideoJobStatus status;
  final String stage;
  final String? scenePlan;
  final int retryCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory VideoJob.fromJson(Map<String, dynamic> json) {
    final retryCount = json['retry_count'];
    final scenePlan = json['scene_plan'];
    final created = DateTime.tryParse(_required(json, 'created_at'));
    final updated = DateTime.tryParse(_required(json, 'updated_at'));
    if (retryCount is! int ||
        (scenePlan != null && scenePlan is! String) ||
        created == null ||
        updated == null) {
      throw const FormatException('Unexpected video job response.');
    }
    return VideoJob(
      id: _required(json, 'id'),
      prompt: _required(json, 'prompt'),
      format: _format(_required(json, 'format')),
      status: _status(_required(json, 'status')),
      stage: _required(json, 'stage'),
      scenePlan: scenePlan as String?,
      retryCount: retryCount,
      createdAt: created,
      updatedAt: updated,
    );
  }

  String get statusLabel => switch (status) {
    VideoJobStatus.awaitingReview => 'awaiting review',
    _ => status.name,
  };
}

class VideoJobEvent {
  const VideoJobEvent({
    required this.kind,
    required this.comment,
    required this.createdAt,
  });
  final String kind;
  final String? comment;
  final DateTime createdAt;

  factory VideoJobEvent.fromJson(Map<String, dynamic> json) {
    final comment = json['comment'];
    final at = DateTime.tryParse(_required(json, 'created_at'));
    if (comment != null && comment is! String || at == null) {
      throw const FormatException('Unexpected video event response.');
    }
    return VideoJobEvent(
      kind: _required(json, 'kind'),
      comment: comment as String?,
      createdAt: at,
    );
  }
}

class VideoAsset {
  const VideoAsset({
    required this.id,
    required this.originalName,
    required this.contentType,
  });
  final String id;
  final String originalName;
  final String contentType;

  factory VideoAsset.fromJson(Map<String, dynamic> json) => VideoAsset(
    id: _required(json, 'id'),
    originalName: _required(json, 'original_name'),
    contentType: _required(json, 'content_type'),
  );
}

class VideoJobDetail {
  const VideoJobDetail({
    required this.job,
    required this.assets,
    required this.outputAvailable,
  });
  final VideoJob job;
  final List<VideoAsset> assets;
  final bool outputAvailable;
}

class VideoAgentHealth {
  const VideoAgentHealth({
    required this.ready,
    required this.rendererAvailable,
    required this.youtubeOAuthConfigured,
  });
  final bool ready;
  final bool rendererAvailable;
  final bool youtubeOAuthConfigured;

  factory VideoAgentHealth.fromJson(Map<String, dynamic> json) {
    final config = json['configuration'];
    if (config is! Map) {
      throw const FormatException('Unexpected health response.');
    }
    final status = json['status'];
    final renderer = config['renderer_available'];
    final oauth = config['youtube_oauth_configured'];
    if (status is! String ||
        renderer is! bool ||
        (oauth != null && oauth is! bool)) {
      throw const FormatException('Unexpected health response.');
    }
    return VideoAgentHealth(
      ready: status == 'ready',
      rendererAvailable: renderer,
      youtubeOAuthConfigured: oauth as bool? ?? false,
    );
  }
}

class VideoReference {
  const VideoReference({
    required this.name,
    required this.bytes,
    required this.contentType,
  });
  final String name;
  final List<int> bytes;
  final String contentType;
}

class VideoDelivery {
  const VideoDelivery({required this.mode});
  final String mode;
}

abstract interface class VideoProductionService {
  bool get configured;
  Future<VideoAgentHealth> health();
  Future<List<VideoJob>> listJobs();
  Future<VideoJobDetail> jobDetail(String id);
  Future<List<VideoJobEvent>> history(String id);
  Uri outputUri(String id);
  Uri assetUri(String id);
  Future<VideoJob> createJob({
    required String prompt,
    required VideoFormat format,
    List<VideoReference> references = const [],
  });
  Future<VideoJob> updateScenePlan(String id, String scenePlan);
  Future<VideoJob> start(String id);
  Future<VideoJob> review(String id, VideoReviewAction action, String? comment);
  Future<VideoDelivery> deliver(String id, {String visibility = 'private'});
}
