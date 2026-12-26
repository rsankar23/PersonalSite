/// Authenticated browser requests rely on the Cloudflare Access session. This client
/// never sends application secrets, and it redacts transport failures.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'video_production_http_client.dart';

import 'video_production.dart';

const String kLtxVideoAgentUrl = String.fromEnvironment('LTX_VIDEO_AGENT_URL');

typedef VideoRequestSender =
    Future<http.StreamedResponse> Function(http.BaseRequest request);

class VideoProductionException implements Exception {
  const VideoProductionException(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class HttpVideoProductionClient implements VideoProductionService {
  HttpVideoProductionClient({
    String? baseUrl,
    http.Client? httpClient,
    VideoRequestSender? requestSender,
  }) : _base = _normalise(baseUrl ?? kLtxVideoAgentUrl),
       _http = httpClient ?? createCredentialedHttpClient(),
       _requestSender = requestSender;

  static const _timeout = Duration(seconds: 15);
  final String? _base;
  final http.Client _http;
  final VideoRequestSender? _requestSender;

  @override
  bool get configured => _base != null;
  String? get baseUrl => _base;

  static String? _normalise(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    return trimmed;
  }

  @override
  Future<VideoAgentHealth> health() async =>
      VideoAgentHealth.fromJson(await _object('GET', '/v1/health'));

  @override
  Future<List<VideoJob>> listJobs() async {
    final body = await _object('GET', '/v1/jobs');
    final jobs = body['jobs'];
    if (jobs is! List) {
      throw const VideoProductionException(
        'Unexpected response (HTTP 200).',
        status: 200,
      );
    }
    try {
      return jobs
          .map(
            (value) =>
                VideoJob.fromJson((value as Map).cast<String, dynamic>()),
          )
          .toList();
    } catch (_) {
      throw const VideoProductionException(
        'Unexpected response (HTTP 200).',
        status: 200,
      );
    }
  }

  @override
  Future<VideoJobDetail> jobDetail(String id) async {
    final body = await _object('GET', '/v1/jobs/${Uri.encodeComponent(id)}');
    final job = _job(body);
    final assets = body['assets'];
    final outputAvailable = body['output_available'];
    if (assets is! List || outputAvailable is! bool) {
      throw const VideoProductionException(
        'Unexpected response (HTTP 200).',
        status: 200,
      );
    }
    try {
      return VideoJobDetail(
        job: job,
        assets: assets
            .map(
              (value) =>
                  VideoAsset.fromJson((value as Map).cast<String, dynamic>()),
            )
            .toList(),
        outputAvailable: outputAvailable,
      );
    } catch (_) {
      throw const VideoProductionException(
        'Unexpected response (HTTP 200).',
        status: 200,
      );
    }
  }

  @override
  Future<List<VideoJobEvent>> history(String id) async {
    final body = await _object(
      'GET',
      '/v1/jobs/${Uri.encodeComponent(id)}/history',
    );
    final events = body['events'];
    if (events is! List) {
      throw const VideoProductionException(
        'Unexpected response (HTTP 200).',
        status: 200,
      );
    }
    try {
      return events
          .map(
            (value) =>
                VideoJobEvent.fromJson((value as Map).cast<String, dynamic>()),
          )
          .toList();
    } catch (_) {
      throw const VideoProductionException(
        'Unexpected response (HTTP 200).',
        status: 200,
      );
    }
  }

  @override
  Uri outputUri(String id) =>
      _uri('/v1/jobs/${Uri.encodeComponent(id)}/output');

  @override
  Uri assetUri(String id) => _uri('/v1/assets/${Uri.encodeComponent(id)}');

  @override
  Future<VideoJob> createJob({
    required String prompt,
    required VideoFormat format,
    List<VideoReference> references = const [],
  }) async {
    final request = http.MultipartRequest('POST', _uri('/v1/jobs'))
      ..fields['prompt'] = prompt
      ..fields['format'] = format.name;
    for (final reference in references) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'references',
          reference.bytes,
          filename: reference.name,
          contentType: MediaType.parse(reference.contentType),
        ),
      );
    }
    return _job(await _send(request));
  }

  @override
  Future<VideoJob> updateScenePlan(String id, String scenePlan) async => _job(
    await _object(
      'PUT',
      '/v1/jobs/${Uri.encodeComponent(id)}/scene-plan',
      json: {'scene_plan': scenePlan},
    ),
  );

  @override
  Future<VideoJob> start(String id) async =>
      _job(await _object('POST', '/v1/jobs/${Uri.encodeComponent(id)}/start'));

  @override
  Future<VideoJob> review(
    String id,
    VideoReviewAction action,
    String? comment,
  ) async => _job(
    await _object(
      'POST',
      '/v1/jobs/${Uri.encodeComponent(id)}/review',
      json: {
        'action': action.name,
        if (comment != null && comment.trim().isNotEmpty)
          'comment': comment.trim(),
      },
    ),
  );

  @override
  Future<VideoDelivery> deliver(
    String id, {
    String visibility = 'private',
  }) async {
    final response = await _object(
      'POST',
      '/v1/jobs/${Uri.encodeComponent(id)}/deliver',
      json: {'visibility': visibility},
    );
    final delivery = response['delivery'];
    if (delivery is! String || delivery.isEmpty) {
      throw const VideoProductionException(
        'Unexpected response (HTTP 200).',
        status: 200,
      );
    }
    return VideoDelivery(mode: delivery);
  }

  VideoJob _job(Map<String, dynamic> body) {
    final value = body['job'];
    if (value is! Map) {
      throw const VideoProductionException(
        'Unexpected response (HTTP 200).',
        status: 200,
      );
    }
    try {
      return VideoJob.fromJson(value.cast<String, dynamic>());
    } catch (_) {
      throw const VideoProductionException(
        'Unexpected response (HTTP 200).',
        status: 200,
      );
    }
  }

  Future<Map<String, dynamic>> _object(
    String method,
    String path, {
    Map<String, Object?>? json,
  }) async {
    final request = http.Request(method, _uri(path));
    if (json != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(json);
    }
    return _send(request);
  }

  Uri _uri(String path) {
    final base = _base;
    if (base == null) {
      throw const VideoProductionException(
        'Video service URL is not configured (LTX_VIDEO_AGENT_URL).',
      );
    }
    return Uri.parse('$base$path');
  }

  Future<Map<String, dynamic>> _send(http.BaseRequest request) async {
    final http.StreamedResponse response;
    try {
      response = await (_requestSender?.call(request) ?? _http.send(request))
          .timeout(_timeout);
    } catch (_) {
      throw const VideoProductionException(
        'Could not reach the video production service.',
      );
    }
    final bytes = await response.stream.toBytes();
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      decoded = null;
    }
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        decoded is Map) {
      return decoded.cast<String, dynamic>();
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw VideoProductionException(
        'Access to the video service was denied.',
        status: response.statusCode,
      );
    }
    if (response.statusCode == 404) {
      throw const VideoProductionException(
        'Video resource not found.',
        status: 404,
      );
    }
    throw VideoProductionException(
      'Video service request failed (HTTP ${response.statusCode}).',
      status: response.statusCode,
    );
  }

  void close() => _http.close();
}
