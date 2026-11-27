/// Network client for the publications API. No logging; no body or header ever reaches an exception.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'publication.dart';

const String kBackendUrl = String.fromEnvironment('MEDIUM_AGENT_URL');

class PublicationsException implements Exception {
  const PublicationsException(this.message, {this.status});

  final String message;
  final int? status;

  @override
  String toString() => message;
}

class PublicationsClient {
  PublicationsClient({String? baseUrl, http.Client? httpClient})
      : _base = _normalise(baseUrl ?? kBackendUrl),
        _http = httpClient ?? http.Client();

  static const _timeout = Duration(seconds: 15);

  final String? _base;
  final http.Client _http;

  /// The validated backend origin (no trailing slash), or null when not configured.
  String? get baseUrl => _base;

  bool get configured => _base != null;

  static String? _normalise(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
    final u = Uri.tryParse(trimmed);
    if (u == null || !u.hasAuthority || u.host.isEmpty) return null;
    return u.scheme == 'http' || u.scheme == 'https' ? trimmed : null;
  }

  /// With [bust] a cache-buster query is added so a fresh copy is fetched (the router ignores queries).
  Future<List<Publication>> list({bool bust = false}) async {
    final body = await _send('GET', '/public/publications', bust: bust);
    return Publication.parseList(body);
  }

  Future<Publication> detail(String slug, {bool bust = false}) async {
    final body = await _send('GET', '/public/publications/${Uri.encodeComponent(slug)}', bust: bust);
    final pub = Publication.fromJson(body);
    if (pub.slug.isEmpty) throw const PublicationsException('Unexpected response (HTTP 200).', status: 200);
    return pub;
  }

  /// Returns the stored channel record (`{status, url, ...}`) so the caller can merge it locally.
  Future<Map<String, Object?>> recordChannelUrl(String slug, String channel, String url,
      {required String apiKey, bool customDomain = false}) async {
    final body = await _send('POST', _channelPath(slug, channel, 'record'),
        apiKey: apiKey, json: {'url': url, if (customDomain) 'custom_domain': true});
    return _record(body);
  }

  Future<Map<String, Object?>> shareChannel(String slug, String channel,
      {required String apiKey, String? linkChannel, String? commentary}) async {
    final body = await _send('POST', _channelPath(slug, channel, 'share'), apiKey: apiKey, json: {
      if (linkChannel != null && linkChannel.isNotEmpty) 'link_channel': linkChannel,
      if (commentary != null && commentary.trim().isNotEmpty) 'commentary': commentary.trim(),
    });
    return _record(body);
  }

  void close() => _http.close();

  String _channelPath(String slug, String channel, String action) =>
      '/publications/${Uri.encodeComponent(slug)}/channels/${Uri.encodeComponent(channel)}/$action';

  Map<String, Object?> _record(Object? body) {
    final rec = body is Map ? body['record'] : null;
    if (rec is! Map) throw const PublicationsException('Unexpected response (HTTP 200).', status: 200);
    return rec.map((k, v) => MapEntry(k.toString(), v));
  }

  Future<Object?> _send(String method, String path,
      {String? apiKey, Map<String, Object?>? json, bool bust = false}) async {
    final base = _base;
    if (base == null) {
      throw const PublicationsException('Backend URL is not configured (MEDIUM_AGENT_URL).');
    }
    final uri = Uri.parse('$base$path').replace(
      queryParameters: bust ? {'_': DateTime.now().millisecondsSinceEpoch.toString()} : null,
    );
    final headers = <String, String>{
      if (json != null) 'content-type': 'application/json',
      if (apiKey != null) 'x-api-key': apiKey,
    };
    final http.Response res;
    try {
      final req = method == 'GET'
          ? _http.get(uri, headers: headers)
          : _http.post(uri, headers: headers, body: jsonEncode(json ?? const {}));
      res = await req.timeout(_timeout);
    } catch (_) {
      throw const PublicationsException('Could not reach the backend.');
    }
    final status = res.statusCode;
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      decoded = null;
    }
    if (status >= 200 && status < 300) {
      if (decoded == null) throw PublicationsException('Unexpected response (HTTP $status).', status: status);
      return decoded;
    }
    if (status == 401) throw PublicationsException('The API key was rejected.', status: status);
    if (status == 404) throw PublicationsException('Not found.', status: status);
    final err = decoded is Map ? decoded['error'] : null;
    if (err is String && err.isNotEmpty) {
      throw PublicationsException(err.length > 300 ? err.substring(0, 300) : err, status: status);
    }
    throw PublicationsException('Unexpected response (HTTP $status).', status: status);
  }
}
