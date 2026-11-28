import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/tokens.dart';

/// Responsive helpers derived from the current viewport width.
class Responsive {
  Responsive(this.width);
  factory Responsive.of(BuildContext context) =>
      Responsive(MediaQuery.sizeOf(context).width);

  final double width;
  bool get wide => width >= Breakpoints.wide;
  double get hPad => wide ? (width >= 1200 ? 80 : 40) : 22;
}

/// Full-bleed background with content centered to [Breakpoints.maxContent].
class Band extends StatelessWidget {
  const Band({
    super.key,
    required this.child,
    this.color,
    this.gradient,
    this.border,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final Color? color;
  final Gradient? gradient;
  final Border? border;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final r = Responsive.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: color, gradient: gradient, border: border),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Breakpoints.maxContent),
          child: Padding(
            padding: padding.copyWith(left: r.hPad, right: r.hPad),
            child: child,
          ),
        ),
      ),
    );
  }
}

Future<void> openLink(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url));
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Could not open $url')));
  }
}

void showComingSoon(BuildContext context, String what) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text('$what is not built yet.')));
}

/// Mono, uppercase section label, e.g. "01 / PROFESSIONAL EXPERIENCE".
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    return Text(text,
        style: AppText.mono(wide ? 11 : 10,
            color: AppColors.accent, height: 1.2, spacing: wide ? 0 : 0.8));
  }
}

/// Rectangular action button used in the nav and profile actions.
class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool primary;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? AppColors.onAccent : AppColors.ink;
    final wide = Responsive.of(context).wide;
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: wide ? 15 : 17, color: fg),
          SizedBox(width: wide ? 8 : 10),
        ],
        Text(label,
            style: AppText.sans(wide ? 13 : 14,
                color: fg,
                height: 1.2,
                weight: FontWeight.w600)),
      ],
    );
    final button = Semantics(
      button: true,
      label: label,
      child: Material(
        color: primary ? AppColors.accent : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(
              color: primary ? AppColors.accent : AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: wide ? 40 : 48),
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: wide ? 16 : 14, vertical: wide ? 11 : 12),
              child: Center(
                  widthFactor: expand ? null : 1, heightFactor: 1, child: child),
            ),
          ),
        ),
      ),
    );
    // Keep intrinsic height inside parents that offer a tall, loose box.
    return expand ? button : Center(widthFactor: 1, heightFactor: 1, child: button);
  }
}

/// Plain text link with hover underline.
class TextLink extends StatefulWidget {
  const TextLink(this.text, {super.key, required this.style, this.onTap});
  final String text;
  final TextStyle style;
  final VoidCallback? onTap;

  @override
  State<TextLink> createState() => _TextLinkState();
}

class _TextLinkState extends State<TextLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Text(
          widget.text,
          style: widget.style.copyWith(
            decoration: _hover ? TextDecoration.underline : null,
            decorationColor: widget.style.color,
          ),
        ),
      ),
    );
  }
}
