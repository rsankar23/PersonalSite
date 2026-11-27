/// Publication models parsed defensively from the backend's public JSON.
/// Pure Dart (no Flutter import) so it can be checked with plain `dart run`.
library;

String _str(Object? v) => v is String ? v : '';

String? _strOrNull(Object? v) => v is String && v.isNotEmpty ? v : null;

List<Object?> _list(Object? v) => v is List ? v : const [];

Map<String, Object?> _map(Object? v) =>
    v is Map ? v.map((k, val) => MapEntry(k.toString(), val)) : const {};

/// Keeps a URL only when it is http(s) with a host.
String? _httpUrl(Object? v) {
  final s = _strOrNull(v);
  if (s == null) return null;
  final u = Uri.tryParse(s);
  if (u == null || !u.hasAuthority || u.host.isEmpty) return null;
  return u.scheme == 'http' || u.scheme == 'https' ? s : null;
}

const _channelLabels = {'site': 'Site', 'medium': 'Medium', 'linkedin': 'LinkedIn'};

class ChannelInfo {
  const ChannelInfo({required this.key, required this.status, this.url});

  final String key;

  /// pending | draft | published (other strings are tolerated).
  final String status;
  final String? url;

  bool get published => status == 'published';

  String get label =>
      _channelLabels[key] ?? (key.isEmpty ? key : key[0].toUpperCase() + key.substring(1));
}

class PublicationImage {
  const PublicationImage({required this.url, this.alt = '', this.caption = ''});

  final String url;
  final String alt;
  final String caption;

  static PublicationImage? tryParse(Object? json) {
    final m = _map(json);
    final url = _httpUrl(m['url']);
    return url == null ? null : PublicationImage(url: url, alt: _str(m['alt']), caption: _str(m['caption']));
  }
}

class Publication {
  const Publication({
    required this.slug,
    required this.title,
    this.subtitle = '',
    this.seoDescription = '',
    this.tags = const [],
    this.publishedAt,
    this.url,
    this.hero,
    this.channels = const [],
    this.markdown,
  });

  final String slug;
  final String title;
  final String subtitle;
  final String seoDescription;
  final List<String> tags;
  final DateTime? publishedAt;

  /// Canonical site URL.
  final String? url;
  final PublicationImage? hero;

  /// Server order preserved.
  final List<ChannelInfo> channels;

  /// Present on detail responses only.
  final String? markdown;

  factory Publication.fromJson(Object? json) {
    final m = _map(json);
    final channels = <ChannelInfo>[];
    _map(m['channels']).forEach((key, value) {
      final c = _map(value);
      channels.add(ChannelInfo(
        key: key,
        status: c.isEmpty ? 'pending' : (_strOrNull(c['status']) ?? 'pending'),
        url: _httpUrl(c['url']),
      ));
    });
    return Publication(
      slug: _str(m['slug']),
      title: _str(m['title']),
      subtitle: _str(m['subtitle']),
      seoDescription: _str(m['seo_description']),
      tags: [for (final t in _list(m['tags'])) if (t is String && t.isNotEmpty) t],
      publishedAt: DateTime.tryParse(_str(m['published_at'])),
      url: _httpUrl(m['url']),
      hero: PublicationImage.tryParse(m['hero']),
      channels: channels,
      markdown: _strOrNull(m['markdown']),
    );
  }

  /// Accepts a bare list or `{"publications": [...]}`. Items without a slug are skipped.
  static List<Publication> parseList(Object? json) {
    final items = json is Map ? _list(json['publications']) : _list(json);
    return [for (final i in items) Publication.fromJson(i)].where((p) => p.slug.isNotEmpty).toList();
  }

  ChannelInfo? channel(String key) {
    for (final c in channels) {
      if (c.key == key) return c;
    }
    return null;
  }

  /// A copy with one channel replaced from an owner-action `record` map (`{status, url, ...}`).
  /// Used to update local state without refetching.
  Publication withChannel(String key, Object? record) {
    final r = _map(record);
    final next = ChannelInfo(
      key: key,
      status: _strOrNull(r['status']) ?? 'pending',
      url: _httpUrl(r['url']),
    );
    final found = channels.any((c) => c.key == key);
    return Publication(
      slug: slug,
      title: title,
      subtitle: subtitle,
      seoDescription: seoDescription,
      tags: tags,
      publishedAt: publishedAt,
      url: url,
      hero: hero,
      channels: found ? [for (final c in channels) c.key == key ? next : c] : [...channels, next],
      markdown: markdown,
    );
  }
}
