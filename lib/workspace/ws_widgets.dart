import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Small building blocks shared across the private workspace screens.

enum PillTone { neutral, amber, blue, green, red }

class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, this.tone = PillTone.neutral});
  final String text;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      PillTone.neutral => (AppColors.surfaceMuted, AppColors.muted),
      PillTone.amber => (AppColors.amberBg, AppColors.amberText),
      PillTone.blue => (AppColors.accentTint, AppColors.accent),
      PillTone.green => (AppColors.greenBg, AppColors.greenText),
      PillTone.red => (AppColors.errorBg, AppColors.errorText),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: AppText.sans(11, color: fg, height: 1.1)),
    );
  }
}

class WsCard extends StatelessWidget {
  const WsCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.color = AppColors.surface,
    this.borderColor = AppColors.border,
    this.radius = 8,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final Color borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: box),
    );
  }
}

class MonoLabel extends StatelessWidget {
  const MonoLabel(this.text,
      {super.key, this.color = AppColors.muted, this.size = 10});
  final String text;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: AppText.mono(size, color: color, height: 1.3));
}

/// Dense rectangular button used in the workspace.
class WsButton extends StatelessWidget {
  const WsButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.expand = false,
    this.dark = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;
  final bool expand;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    final Color bg = disabled
        ? AppColors.surfaceMuted
        : primary
            ? AppColors.accent
            : dark
                ? AppColors.ink
                : AppColors.surface;
    final Color fg = disabled
        ? AppColors.muted
        : primary
            ? AppColors.onAccent
            : dark
                ? AppColors.background
                : AppColors.ink;
    final borderColor = disabled
        ? AppColors.border
        : primary
            ? AppColors.accent
            : dark
                ? AppColors.ink
                : AppColors.border;

    return Semantics(
      button: true,
      enabled: !disabled,
      label: label,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(color: borderColor),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 15, color: fg),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(label,
                        style: AppText.sans(13,
                            color: fg, height: 1.2, weight: FontWeight.w600),
                        textAlign: TextAlign.center),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DemoBanner extends StatelessWidget {
  const DemoBanner({super.key});

  @override
  Widget build(BuildContext context) => InfoBar(
        'Sample workspace only. All activity, titles, dates, metrics and channel details below are illustrative. No accounts are connected.',
        icon: Icons.info_outline,
      );
}

/// Full-width informational bar with an icon.
class InfoBar extends StatelessWidget {
  const InfoBar(
    this.text, {
    super.key,
    this.icon = Icons.info_outline,
    this.bg = AppColors.surfaceMuted,
    this.fg = AppColors.muted,
  });

  final String text;
  final IconData icon;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 14, color: fg),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: AppText.sans(11, color: fg, height: 1.5)),
          ),
        ],
      ),
    );
  }
}

class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    this.action,
    this.wide = true,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final Widget? action;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MonoLabel(eyebrow),
        const SizedBox(height: 10),
        Semantics(
          header: true,
          child: Text(title, style: AppText.serif(wide ? 38 : 28, height: 1.1)),
        ),
        const SizedBox(height: 10),
        Text(subtitle,
            style: AppText.sans(13, color: AppColors.muted, height: 1.5)),
      ],
    );
    if (action == null) return text;
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [text, const SizedBox(height: 16), action!],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [Expanded(child: text), const SizedBox(width: 16), action!],
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: AppText.sans(12, height: 1.2)),
      );
}

/// Bordered select styled to match the design.
class WsSelect<T> extends StatelessWidget {
  const WsSelect({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    required this.labelOf,
    this.semanticLabel,
  });

  final T value;
  final List<T> items;
  final ValueChanged<T> onChanged;
  final String Function(T) labelOf;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(6),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isExpanded: true,
            borderRadius: BorderRadius.circular(6),
            dropdownColor: AppColors.surface,
            icon: const Icon(Icons.keyboard_arrow_down,
                size: 18, color: AppColors.muted),
            style: AppText.sans(13, height: 1.2),
            items: [
              for (final i in items)
                DropdownMenuItem<T>(
                  value: i,
                  child: Text(labelOf(i),
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sans(13, height: 1.2)),
                ),
            ],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      ),
    );
  }
}

class WsCheckbox extends StatelessWidget {
  const WsCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.labelStyle,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: value,
      label: label,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: value ? AppColors.accent : AppColors.surface,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                      color: value ? AppColors.accent : AppColors.muted),
                ),
                child: value
                    ? const Icon(Icons.check, size: 12, color: AppColors.onAccent)
                    : null,
              ),
              const SizedBox(width: 9),
              Flexible(
                child: Text(label,
                    style: labelStyle ??
                        AppText.sans(12, color: AppColors.ink, height: 1.3)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class WsSwitch extends StatelessWidget {
  const WsSwitch({super.key, required this.value, this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 36,
          height: 20,
          padding: const EdgeInsets.all(2),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          decoration: BoxDecoration(
            color: value ? AppColors.accent : AppColors.border,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Container(
            width: 16,
            height: 16,
            decoration: const BoxDecoration(
                color: Colors.white, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}

Future<T?> showWsDialog<T>(BuildContext context, WidgetBuilder builder) {
  return showDialog<T>(
    context: context,
    barrierColor: AppColors.scrim,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: builder(ctx),
        ),
      ),
    ),
  );
}

class DialogHeader extends StatelessWidget {
  const DialogHeader(this.eyebrow, this.title, {super.key, this.subtitle});
  final String eyebrow;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            MonoLabel(eyebrow, color: AppColors.accent),
            IconButton(
              tooltip: 'Close',
              visualDensity: VisualDensity.compact,
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close, size: 20, color: AppColors.ink),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Semantics(
          header: true,
          child: Text(title, style: AppText.serif(26, height: 1.1)),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 12),
          Text(subtitle!,
              style: AppText.sans(12, color: AppColors.muted, height: 1.6)),
        ],
      ],
    );
  }
}

/// Decoration used for text inputs.
InputDecoration wsInput({String? hint, bool error = false}) {
  OutlineInputBorder b(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: c),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: AppText.sans(13, color: AppColors.muted),
    filled: true,
    fillColor: AppColors.surface,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    enabledBorder: b(error ? AppColors.errorBorder : AppColors.border),
    focusedBorder: b(error ? AppColors.errorBorder : AppColors.accent),
    errorBorder: b(AppColors.errorBorder),
    focusedErrorBorder: b(AppColors.errorBorder),
  );
}

/// Green reassurance note shown on both agent pages.
class ApprovalNote extends StatelessWidget {
  const ApprovalNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.greenBg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.verified_user_outlined,
              size: 15, color: AppColors.greenText),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your approval comes first',
                    style: AppText.sans(11,
                        color: AppColors.greenText,
                        height: 1.4,
                        weight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(
                  'Nothing publishes without Revath’s approval. Demo mode cannot publish or run live agents.',
                  style: AppText.sans(11, color: AppColors.greenText, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Card with a bold title and an optional trailing widget.
class TitledCard extends StatelessWidget {
  const TitledCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.padding = const EdgeInsets.all(22),
  });

  final String title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return WsCard(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title,
                  style: AppText.sans(14, height: 1.3, weight: FontWeight.w600)),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// Two-column layout on wide screens, stacked on narrow ones.
class SplitLayout extends StatelessWidget {
  const SplitLayout({
    super.key,
    required this.wide,
    required this.main,
    required this.side,
    this.mainFlex = 700,
    this.sideFlex = 369,
    this.gap = 24,
  });

  final bool wide;
  final Widget main;
  final Widget side;
  final int mainFlex;
  final int sideFlex;
  final double gap;

  @override
  Widget build(BuildContext context) {
    if (!wide) {
      return Column(children: [main, SizedBox(height: gap), side]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: mainFlex, child: main),
        SizedBox(width: gap),
        Expanded(flex: sideFlex, child: side),
      ],
    );
  }
}

void demoSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
