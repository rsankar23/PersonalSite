import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/publication.dart';
import '../data/publications_client.dart';
import '../state/workspace_state.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import 'workspace_shell.dart';
import 'ws_widgets.dart';

const _mediumImportUrl = 'https://medium.com/p/import';
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _date(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  return '${_months[l.month - 1]} ${l.day}, ${l.year}';
}

PillTone _tone(String status) => switch (status) {
      'published' => PillTone.green,
      'draft' => PillTone.amber,
      _ => PillTone.neutral,
    };

IconData _icon(String key) => switch (key) {
      'site' => Icons.language,
      'medium' => Icons.edit_note_outlined,
      'linkedin' => Icons.work_outline,
      _ => Icons.hub_outlined,
    };

bool _isHttps(String v) {
  final u = Uri.tryParse(v.trim());
  return u != null && u.scheme == 'https' && u.host.isNotEmpty;
}

Future<void> _copy(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) demoSnack(context, 'Copied');
}

enum _Phase { notConfigured, loading, error, empty, data }

class PublicationsPage extends StatefulWidget {
  const PublicationsPage({super.key});

  @override
  State<PublicationsPage> createState() => _PublicationsPageState();
}

class _PublicationsPageState extends State<PublicationsPage> {
  late final PublicationsClient _client;
  _Phase _phase = _Phase.loading;
  String _error = '';
  List<Publication> _items = const [];
  String? _selected;
  bool _showDetail = false; // narrow layout only
  final Map<String, Publication> _details = {};
  bool _detailLoading = false;
  String? _detailError;
  int _loadSeq = 0;
  int _detailSeq = 0;
  bool _busy = false;
  String? _ownerError;

  @override
  void initState() {
    super.initState();
    _client = PublicationsClient();
    if (_client.configured) {
      _loadList(bust: true);
    } else {
      _phase = _Phase.notConfigured;
    }
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  String _messageOf(Object e) => e is PublicationsException ? e.message : 'Something went wrong.';

  Future<void> _loadList({bool bust = false}) async {
    final seq = ++_loadSeq;
    setState(() {
      _phase = _Phase.loading;
      _error = '';
    });
    try {
      final items = await _client.list(bust: bust);
      if (!mounted || seq != _loadSeq) return;
      _details.clear();
      final keep = items.any((p) => p.slug == _selected) ? _selected : null;
      setState(() {
        _items = items;
        _phase = items.isEmpty ? _Phase.empty : _Phase.data;
        _selected = keep ?? (items.isEmpty ? null : items.first.slug);
        if (keep == null) _showDetail = false;
      });
      if (_selected != null) _loadDetail(_selected!, bust: bust);
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _phase = _Phase.error;
        _error = _messageOf(e);
      });
    }
  }

  Future<void> _loadDetail(String slug, {bool bust = false}) async {
    final seq = ++_detailSeq; // also invalidates any request still in flight for another slug
    final cached = _details[slug];
    if (cached != null) {
      setState(() {
        _detailLoading = false;
        _detailError = null;
      });
      return;
    }
    setState(() {
      _detailLoading = true;
      _detailError = null;
    });
    try {
      final pub = await _client.detail(slug, bust: bust);
      if (!mounted || seq != _detailSeq) return;
      setState(() {
        _details[slug] = pub;
        _detailLoading = false;
      });
    } catch (e) {
      if (!mounted || seq != _detailSeq) return;
      setState(() {
        _detailLoading = false;
        _detailError = _messageOf(e);
      });
    }
  }

  void _select(String slug) {
    setState(() {
      _selected = slug;
      _showDetail = true;
      _ownerError = null;
    });
    _loadDetail(slug);
  }

  /// Merge an owner-action record into local state. No refetch: public GETs may be cached briefly.
  void _merge(String slug, String channel, Map<String, Object?> record) {
    setState(() {
      _items = [for (final p in _items) p.slug == slug ? p.withChannel(channel, record) : p];
      final d = _details[slug];
      if (d != null) _details[slug] = d.withChannel(channel, record);
    });
  }

  Future<void> _owner(String slug, String channel, String done,
      Future<Map<String, Object?>> Function(String apiKey) call) async {
    final key = WorkspaceScope.read(context).ownerApiKey;
    if (key == null || _busy) return;
    setState(() {
      _busy = true;
      _ownerError = null;
    });
    try {
      final rec = await call(key);
      if (!mounted) return;
      _merge(slug, channel, rec);
      demoSnack(context, done);
    } catch (e) {
      if (mounted) setState(() => _ownerError = _messageOf(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recordMedium(Publication pub, String url, bool custom) => _owner(
        pub.slug,
        'medium',
        'Medium URL recorded.',
        (key) => _client.recordChannelUrl(pub.slug, 'medium', url, apiKey: key, customDomain: custom),
      );

  Future<void> _shareLinkedIn(Publication pub, String link, String commentary) => _owner(
        pub.slug,
        'linkedin',
        'Shared to LinkedIn.',
        (key) => _client.shareChannel(pub.slug, 'linkedin', apiKey: key, linkChannel: link, commentary: commentary),
      );

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    final loading = _phase == _Phase.loading;
    return WorkspaceShell(
      route: Routes.publications,
      crumb: 'Publications',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            eyebrow: 'PUBLICATIONS',
            title: "Everything you've published.",
            subtitle: 'One canonical article on your site, distributed to channels.',
            wide: wide,
            action: _client.configured
                ? WsButton('Refresh', icon: Icons.refresh, onPressed: loading ? null : () => _loadList(bust: true))
                : null,
          ),
          const SizedBox(height: 24),
          const InfoBar(
              'This tab shows live backend data. The demo pill in the top bar applies to the other tabs.'),
          const SizedBox(height: 20),
          _body(wide),
        ],
      ),
    );
  }

  Widget _body(bool wide) {
    switch (_phase) {
      case _Phase.notConfigured:
        return const _Message(
            'Backend not configured. Run ./dev.sh, or build with --dart-define=MEDIUM_AGENT_URL=<api url>.');
      case _Phase.loading:
        return const _ListSkeleton();
      case _Phase.error:
        return _Message(_error, action: WsButton('Retry', icon: Icons.refresh, onPressed: () => _loadList(bust: true)));
      case _Phase.empty:
        return const _Message('No publications yet. Publish an approved draft with POST /drafts/{id}/publish.');
      case _Phase.data:
        final list = _PublicationList(items: _items, selected: _selected, onSelect: _select);
        final detail = _DetailPane(
          pub: _selected == null ? null : _details[_selected],
          loading: _detailLoading,
          error: _detailError,
          onRetry: _selected == null ? null : () => _loadDetail(_selected!, bust: true),
          busy: _busy,
          ownerError: _ownerError,
          onRecordMedium: _recordMedium,
          onShareLinkedIn: _shareLinkedIn,
          wide: wide,
        );
        const keyCard = Padding(padding: EdgeInsets.only(bottom: 20), child: _OwnerKeyCard());
        if (wide) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            keyCard,
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 380, child: list),
              const SizedBox(width: 24),
              Expanded(flex: 720, child: detail),
            ]),
          ]);
        }
        if (!_showDetail) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [list]);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextLink('← All publications',
              style: AppText.sans(12, color: AppColors.accent), onTap: () => setState(() => _showDetail = false)),
          const SizedBox(height: 14),
          keyCard,
          detail,
        ]);
    }
  }
}

// ------------------------------------------------------------------ states

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return WsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: AppText.sans(13, color: AppColors.muted, height: 1.6)),
          if (action != null) ...[const SizedBox(height: 14), action!],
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
        decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(4)),
      );
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: AppColors.accentTint, borderRadius: BorderRadius.circular(4)),
          child: Row(children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent),
            ),
            const SizedBox(width: 12),
            Text('Loading publications…',
                style: AppText.sans(12, color: AppColors.accent, height: 1.3, weight: FontWeight.w500)),
          ]),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < 3; i++) ...[
          const WsCard(
            child: Row(children: [
              _Bone(w: 64, h: 64),
              SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _Bone(h: 12),
                  SizedBox(height: 10),
                  _Bone(w: 140),
                  SizedBox(height: 10),
                  _Bone(w: 90),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

// -------------------------------------------------------------------- list

class _Thumb extends StatelessWidget {
  const _Thumb(this.hero, this.ownUrl);
  final PublicationImage? hero;
  final String? ownUrl;
  static const double size = 64;

  @override
  Widget build(BuildContext context) {
    Widget placeholder() => Container(
          width: size,
          height: size,
          color: AppColors.surfaceMuted,
          child: const Icon(Icons.image_outlined, color: AppColors.muted, size: 22),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: hero == null || !_sameOrigin(Uri.parse(hero!.url), ownUrl)
          ? placeholder()
          : Image.network(
              hero!.url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: (size * 2).round(),
              semanticLabel: hero!.alt,
              errorBuilder: (_, __, ___) => placeholder(),
            ),
    );
  }
}

class _ChannelPills extends StatelessWidget {
  const _ChannelPills(this.channels);
  final List<ChannelInfo> channels;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [for (final c in channels) StatusPill('${c.label} · ${c.status}', tone: _tone(c.status))],
      );
}

class _PublicationList extends StatelessWidget {
  const _PublicationList({required this.items, required this.selected, required this.onSelect});
  final List<Publication> items;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in items) ...[
          WsCard(
            padding: const EdgeInsets.all(14),
            borderColor: p.slug == selected ? AppColors.accent : AppColors.border,
            onTap: () => onSelect(p.slug),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Thumb(p.hero, p.url),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.sans(14, weight: FontWeight.w600, height: 1.3)),
                      const SizedBox(height: 6),
                      MonoLabel(_date(p.publishedAt)),
                      if (p.tags.isNotEmpty)
                        Text(p.tags.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.sans(11, color: AppColors.muted)),
                      const SizedBox(height: 8),
                      _ChannelPills(p.channels),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------------ detail

class _DetailPane extends StatelessWidget {
  const _DetailPane({
    required this.pub,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.busy,
    required this.ownerError,
    required this.onRecordMedium,
    required this.onShareLinkedIn,
    required this.wide,
  });

  final Publication? pub;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  final bool busy;
  final String? ownerError;
  final Future<void> Function(Publication pub, String url, bool custom) onRecordMedium;
  final Future<void> Function(Publication pub, String link, String commentary) onShareLinkedIn;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = pub;
    if (p == null) {
      if (error != null) {
        return _Message(error!, action: onRetry == null ? null : WsButton('Retry', icon: Icons.refresh, onPressed: onRetry));
      }
      return const _ListSkeleton();
    }
    final channels = _ChannelsPanel(
      key: ValueKey(p.slug),
      pub: p,
      busy: busy,
      ownerError: ownerError,
      onRecordMedium: (url, custom) => onRecordMedium(p, url, custom),
      onShareLinkedIn: (link, text) => onShareLinkedIn(p, link, text),
    );
    final article = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MonoLabel(_date(p.publishedAt)),
        const SizedBox(height: 8),
        Semantics(header: true, child: Text(p.title, style: AppText.serif(wide ? 30 : 22, height: 1.1))),
        if (p.subtitle.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(p.subtitle, style: AppText.sans(14, color: AppColors.muted, height: 1.5)),
        ],
        if (p.hero != null && _sameOrigin(Uri.parse(p.hero!.url), p.url)) ...[
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              p.hero!.url,
              width: double.infinity,
              fit: BoxFit.fitWidth,
              semanticLabel: p.hero!.alt,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
          if (p.hero!.caption.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(p.hero!.caption, style: AppText.sans(11, color: AppColors.muted)),
          ],
        ],
        const SizedBox(height: 18),
        if (p.markdown != null)
          WsCard(padding: const EdgeInsets.all(24), child: _Article(markdown: p.markdown!, ownUrl: p.url)),
        if (error != null) ...[
          const SizedBox(height: 10),
          Text(error!, style: AppText.sans(12, color: AppColors.errorText)),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: wide
          ? [channels, const SizedBox(height: 20), article]
          : [article, const SizedBox(height: 20), channels],
    );
  }
}

bool _sameOrigin(Uri a, String? base) {
  final b = base == null ? null : Uri.tryParse(base);
  return b != null && a.scheme == b.scheme && a.host == b.host && a.port == b.port;
}

Future<void> _openHttp(String? href) async {
  final u = href == null ? null : Uri.tryParse(href);
  if (u != null && (u.scheme == 'http' || u.scheme == 'https') && u.host.isNotEmpty) {
    await launchUrl(u);
  }
}

class _Article extends StatelessWidget {
  const _Article({required this.markdown, required this.ownUrl});
  final String markdown;

  /// The publication's own URL; images are only fetched from its origin (where the backend publishes).
  final String? ownUrl;

  @override
  Widget build(BuildContext context) {
    final body = AppText.sans(14, height: 1.7);
    final sheet = MarkdownStyleSheet(
      p: body,
      h1: AppText.serif(22),
      h2: AppText.serif(20),
      h3: AppText.serif(18),
      h4: AppText.sans(15, weight: FontWeight.w600),
      a: AppText.sans(14, color: AppColors.accent, height: 1.7).copyWith(decoration: TextDecoration.underline),
      strong: body.copyWith(fontWeight: FontWeight.w600),
      em: body.copyWith(fontStyle: FontStyle.italic),
      code: AppText.mono(12, color: AppColors.ink),
      codeblockPadding: const EdgeInsets.all(14),
      codeblockDecoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(6)),
      blockquote: AppText.sans(14, color: AppColors.muted, height: 1.7),
      blockquoteDecoration: const BoxDecoration(border: Border(left: BorderSide(color: AppColors.border, width: 3))),
      listBullet: body,
      tableBody: AppText.sans(12),
      tableHead: AppText.sans(12, weight: FontWeight.w600),
      tableBorder: TableBorder.all(color: AppColors.border),
    );
    return MarkdownBody(
      data: markdown,
      selectable: false,
      shrinkWrap: true,
      styleSheet: sheet,
      onTapLink: (text, href, title) => _openHttp(href),
      // Only images from the publication's own origin are fetched; any other host is shown as a plain link.
      imageBuilder: (uri, title, alt) {
        if (_sameOrigin(uri, ownUrl)) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Image.network(
              uri.toString(),
              semanticLabel: alt,
              errorBuilder: (_, __, ___) => Text(alt ?? 'Image unavailable', style: AppText.sans(12, color: AppColors.muted)),
            ),
          );
        }
        return TextLink(
          alt?.isNotEmpty == true ? alt! : uri.toString(),
          style: AppText.sans(13, color: AppColors.accent),
          onTap: () => _openHttp(uri.toString()),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- channels

class _ChannelsPanel extends StatelessWidget {
  const _ChannelsPanel({
    super.key,
    required this.pub,
    required this.busy,
    required this.ownerError,
    required this.onRecordMedium,
    required this.onShareLinkedIn,
  });

  final Publication pub;
  final bool busy;
  final String? ownerError;
  final void Function(String url, bool custom) onRecordMedium;
  final void Function(String link, String commentary) onShareLinkedIn;

  @override
  Widget build(BuildContext context) {
    final hasKey = WorkspaceScope.of(context).hasOwnerKey;
    final canAct = hasKey && !busy;
    return TitledCard(
      title: 'Channels',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < pub.channels.length; i++) ...[
            if (i > 0) const Divider(height: 28, color: AppColors.border),
            switch (pub.channels[i].key) {
              'site' => _SiteBlock(channel: pub.channels[i], url: pub.url),
              'medium' => _MediumBlock(
                  channel: pub.channels[i], pub: pub, canAct: canAct, onRecord: onRecordMedium),
              'linkedin' => _LinkedInBlock(
                  channel: pub.channels[i], pub: pub, canAct: canAct, onShare: onShareLinkedIn),
              _ => _ChannelHeader(pub.channels[i], urlActions: true),
            },
          ],
          if (!hasKey) ...[
            const SizedBox(height: 16),
            Text('Enter your owner API key above to enable this.',
                style: AppText.sans(11, color: AppColors.muted)),
          ],
          if (ownerError != null) ...[
            const SizedBox(height: 12),
            Text(ownerError!, style: AppText.sans(12, color: AppColors.errorText, height: 1.5)),
          ],
        ],
      ),
    );
  }
}

class _ChannelHeader extends StatelessWidget {
  const _ChannelHeader(this.channel, {this.urlActions = false, this.urlOverride});
  final ChannelInfo channel;
  final bool urlActions;
  final String? urlOverride;

  @override
  Widget build(BuildContext context) {
    final url = urlOverride ?? channel.url;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(_icon(channel.key), size: 18, color: AppColors.ink),
          const SizedBox(width: 10),
          Text(channel.label, style: AppText.sans(13, weight: FontWeight.w600)),
          const SizedBox(width: 10),
          StatusPill(channel.status, tone: _tone(channel.status)),
        ]),
        if (urlActions && url != null) ...[
          const SizedBox(height: 10),
          _UrlRow(url),
        ],
      ],
    );
  }
}

class _UrlRow extends StatelessWidget {
  const _UrlRow(this.url);
  final String url;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SelectableText(url, style: AppText.mono(11, color: AppColors.ink)),
        WsButton('Open', icon: Icons.open_in_new, onPressed: () => openLink(context, url)),
        WsButton('Copy URL', icon: Icons.copy, onPressed: () => _copy(context, url)),
      ],
    );
  }
}

class _SiteBlock extends StatelessWidget {
  const _SiteBlock({required this.channel, required this.url});
  final ChannelInfo channel;
  final String? url;

  @override
  Widget build(BuildContext context) => _ChannelHeader(channel, urlActions: true, urlOverride: url ?? channel.url);
}

class _MediumBlock extends StatefulWidget {
  const _MediumBlock({required this.channel, required this.pub, required this.canAct, required this.onRecord});
  final ChannelInfo channel;
  final Publication pub;
  final bool canAct;
  final void Function(String url, bool custom) onRecord;

  @override
  State<_MediumBlock> createState() => _MediumBlockState();
}

class _MediumBlockState extends State<_MediumBlock> {
  final _url = TextEditingController();
  bool _custom = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pub = widget.pub;
    final text = _url.text.trim();
    final invalid = text.isNotEmpty && !_isHttps(text);
    final canRecord = widget.canAct && text.isNotEmpty && !invalid;
    final tags = pub.tags.isEmpty ? '(none)' : pub.tags.join(', ');
    // Keep these five steps in step with medium.import_guide in the backend (the guide route needs the API key,
    // the public detail does not, so the app carries its own copy).
    final steps = [
      'Copy the canonical URL above.',
      'Open Medium\'s "Import a story" page and paste the URL.',
      'Check the imported draft (title, images, code blocks) and add the tags: $tags.',
      'Publish on Medium. Medium sets your site as the canonical link.',
      'Paste the Medium story URL below and record it.',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ChannelHeader(widget.channel),
        const SizedBox(height: 12),
        if (pub.url != null) ...[
          const FieldLabel('Canonical URL'),
          Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SelectableText(pub.url!, style: AppText.mono(11, color: AppColors.ink)),
            WsButton('Copy', icon: Icons.copy, onPressed: () => _copy(context, pub.url!)),
            WsButton('Open Medium import', icon: Icons.open_in_new, onPressed: () => openLink(context, _mediumImportUrl)),
          ]),
          const SizedBox(height: 12),
        ],
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('${i + 1}. ${steps[i]}', style: AppText.sans(12, color: AppColors.muted, height: 1.5)),
          ),
        const SizedBox(height: 12),
        if (widget.channel.published && widget.channel.url != null) ...[
          Text('Published on Medium', style: AppText.sans(12, weight: FontWeight.w600)),
          const SizedBox(height: 8),
          _UrlRow(widget.channel.url!),
          const SizedBox(height: 12),
        ],
        const FieldLabel('Medium story URL'),
        TextField(
          controller: _url,
          style: AppText.sans(13),
          keyboardType: TextInputType.url,
          decoration: wsInput(hint: 'https://medium.com/@you/your-story', error: invalid),
          onChanged: (_) => setState(() {}),
        ),
        if (invalid) ...[
          const SizedBox(height: 6),
          Text('Enter a full https:// URL', style: AppText.sans(11, color: AppColors.errorText)),
        ],
        const SizedBox(height: 10),
        WsCheckbox(value: _custom, onChanged: (v) => setState(() => _custom = v), label: 'Custom domain'),
        const SizedBox(height: 10),
        WsButton('Record Medium URL',
            icon: Icons.check, onPressed: canRecord ? () => widget.onRecord(text, _custom) : null),
      ],
    );
  }
}

class _LinkedInBlock extends StatefulWidget {
  const _LinkedInBlock({required this.channel, required this.pub, required this.canAct, required this.onShare});
  final ChannelInfo channel;
  final Publication pub;
  final bool canAct;
  final void Function(String link, String commentary) onShare;

  @override
  State<_LinkedInBlock> createState() => _LinkedInBlockState();
}

class _LinkedInBlockState extends State<_LinkedInBlock> {
  final _commentary = TextEditingController();
  String _link = 'site';

  @override
  void dispose() {
    _commentary.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final go = await showWsDialog<bool>(
      context,
      (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DialogHeader('LINKEDIN', 'Post to LinkedIn?',
              subtitle: 'This publishes a public post on your LinkedIn profile and cannot be undone from here.'),
          const SizedBox(height: 22),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            WsButton('Cancel', onPressed: () => Navigator.of(ctx).pop(false)),
            const SizedBox(width: 10),
            WsButton('Post', primary: true, onPressed: () => Navigator.of(ctx).pop(true)),
          ]),
        ],
      ),
    );
    if (go == true) widget.onShare(_link, _commentary.text);
  }

  @override
  Widget build(BuildContext context) {
    final ch = widget.channel;
    if (ch.published) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _ChannelHeader(ch),
        const SizedBox(height: 10),
        Text('Shared on LinkedIn', style: AppText.sans(12, weight: FontWeight.w600)),
        const SizedBox(height: 8),
        if (ch.url != null)
          _UrlRow(ch.url!)
        else
          Text('Posted, link unavailable. Check your LinkedIn feed.', style: AppText.sans(12, color: AppColors.muted)),
      ]);
    }
    final mediumReady = widget.pub.channel('medium')?.published ?? false;
    final needsMedium = _link == 'medium' && !mediumReady;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ChannelHeader(ch),
        const SizedBox(height: 12),
        const FieldLabel('Link to'),
        WsSelect<String>(
          semanticLabel: 'Link to',
          value: _link,
          items: const ['site', 'medium'],
          labelOf: (v) => v == 'site' ? 'Site (canonical)' : 'Medium',
          onChanged: (v) => setState(() => _link = v),
        ),
        if (needsMedium) ...[
          const SizedBox(height: 6),
          Text('Record the Medium URL first', style: AppText.sans(11, color: AppColors.amberText)),
        ],
        const SizedBox(height: 12),
        const FieldLabel('Commentary (optional)'),
        TextField(
          controller: _commentary,
          style: AppText.sans(13),
          minLines: 3,
          maxLines: 6,
          maxLength: 3000,
          decoration: wsInput(hint: 'Leave blank to use the commentary saved by linkedin/preview'),
        ),
        const SizedBox(height: 10),
        WsButton('Share to LinkedIn',
            icon: Icons.send, primary: true, onPressed: widget.canAct && !needsMedium ? _confirm : null),
      ],
    );
  }
}

// --------------------------------------------------------------- owner key

class _OwnerKeyCard extends StatefulWidget {
  const _OwnerKeyCard();

  @override
  State<_OwnerKeyCard> createState() => _OwnerKeyCardState();
}

class _OwnerKeyCardState extends State<_OwnerKeyCard> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = WorkspaceScope.of(context);
    return WsCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const MonoLabel('OWNER API KEY (kept in memory only, cleared on reload)'),
          const SizedBox(height: 10),
          if (state.hasOwnerKey)
            Row(children: [
              const Icon(Icons.check_circle_outline, size: 16, color: AppColors.greenText),
              const SizedBox(width: 8),
              Expanded(child: Text('Key set for this session', style: AppText.sans(12, color: AppColors.greenText))),
              WsButton('Clear', onPressed: state.clearOwnerApiKey),
            ])
          else
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  autofillHints: null,
                  style: AppText.sans(13),
                  decoration: wsInput(hint: 'x-api-key'),
                  onSubmitted: (v) {
                    state.setOwnerApiKey(v);
                    _ctrl.clear();
                  },
                ),
              ),
              const SizedBox(width: 10),
              WsButton('Use key', primary: true, onPressed: () {
                state.setOwnerApiKey(_ctrl.text);
                _ctrl.clear();
              }),
            ]),
          const SizedBox(height: 10),
          Text(
            'Needed only for recording a Medium URL and sharing to LinkedIn. It is never saved or sent anywhere except your backend.',
            style: AppText.sans(11, color: AppColors.muted, height: 1.5),
          ),
        ],
      ),
    );
  }
}
