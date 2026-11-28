import 'package:flutter/material.dart';

import '../data/resume_data.dart';
import '../data/resume_download.dart';
import '../state/workspace_state.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import '../workspace/workspace_shell.dart';

class ResumePage extends StatefulWidget {
  const ResumePage({super.key});

  @override
  State<ResumePage> createState() => _ResumePageState();
}

class _ResumePageState extends State<ResumePage> {
  final _experienceKey = GlobalKey();
  final _backgroundKey = GlobalKey();
  final _contactKey = GlobalKey();

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(ctx,
        duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
  }

  void _privateWorkspace() {
    final signedIn = WorkspaceScope.read(context).signedIn;
    Navigator.of(context)
        .pushNamed(signedIn ? Routes.overview : Routes.signIn);
  }

  void _downloadResume() => downloadResume(context);

  void _getInTouch() => _scrollTo(_contactKey);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          child: Column(
            children: [
              _Navigation(
                onExperience: () => _scrollTo(_experienceKey),
                onBackground: () => _scrollTo(_backgroundKey),
                onContact: () => _scrollTo(_contactKey),
                onPrivate: _privateWorkspace,
              ),
              _Introduction(
                  onDownload: _downloadResume, onGetInTouch: _getInTouch),
              _ExperienceAndBackground(
                  experienceKey: _experienceKey, backgroundKey: _backgroundKey),
              const _Leadership(),
              _Contact(key: _contactKey, onPrivate: _privateWorkspace),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Navigation

class _Navigation extends StatelessWidget {
  const _Navigation({
    required this.onExperience,
    required this.onBackground,
    required this.onContact,
    required this.onPrivate,
  });

  final VoidCallback onExperience, onBackground, onContact, onPrivate;

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    final linkStyle = AppText.sans(13, height: 1.2);
    const border = Border(bottom: BorderSide(color: AppColors.border));

    if (wide) {
      return Band(
        border: border,
        child: SizedBox(
          height: 96,
          child: Row(
            children: [
              Text('rs.', style: AppText.serif(32, height: 1.18)),
              const SizedBox(width: 18),
              Text('REVATH SANKAR / PERSONAL SITE',
                  style: AppText.mono(10, height: 1.2)),
              const Spacer(),
              TextLink('Experience', style: linkStyle, onTap: onExperience),
              const SizedBox(width: 28),
              TextLink('Background', style: linkStyle, onTap: onBackground),
              const SizedBox(width: 28),
              TextLink('Contact', style: linkStyle, onTap: onContact),
              const SizedBox(width: 28),
              ActionButton(
                label: 'Private workspace',
                icon: Icons.lock_outline,
                onPressed: onPrivate,
              ),
            ],
          ),
        ),
      );
    }

    return Band(
      border: border,
      padding: const EdgeInsets.only(top: 18, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('rs.', style: AppText.serif(32, height: 1.18)),
              ActionButton(
                label: 'Private workspace ↗',
                onPressed: onPrivate,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('REVATH SANKAR / PERSONAL SITE',
              style: AppText.mono(10, spacing: 0.8)),
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextLink('Experience', style: linkStyle, onTap: onExperience),
                TextLink('Background', style: linkStyle, onTap: onBackground),
                TextLink('Contact', style: linkStyle, onTap: onContact),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- Introduction

class _Introduction extends StatelessWidget {
  const _Introduction({required this.onDownload, required this.onGetInTouch});
  final VoidCallback onDownload, onGetInTouch;

  @override
  Widget build(BuildContext context) {
    final r = Responsive.of(context);
    final wide = r.wide;

    final nameSize = wide ? (r.width * 0.059).clamp(64.0, 85.0) : 56.0;

    final profile = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(ResumeData.location,
            style: AppText.mono(wide ? 11 : 10, spacing: wide ? 0 : 0.8)),
        SizedBox(height: wide ? 22 : 24),
        Semantics(
          header: true,
          child: Text(
            ResumeData.name,
            style: AppText.serif(nameSize,
                height: wide ? 1.02 : 0.98, spacing: wide ? null : -1.8),
          ),
        ),
        SizedBox(height: wide ? 22 : 24),
        Text(ResumeData.tagline,
            style: AppText.serif(wide ? 30 : 26, height: 1.18)),
        SizedBox(height: wide ? 22 : 24),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 710),
          child: Text(ResumeData.summary,
              style: AppText.sans(wide ? 15 : 14,
                  color: AppColors.muted, height: wide ? 1.75 : 1.65)),
        ),
        SizedBox(height: wide ? 28 : 24),
        if (wide)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ActionButton(
                label: 'Download resume',
                icon: Icons.file_download_outlined,
                primary: true,
                onPressed: onDownload,
              ),
              const SizedBox(width: 12),
              ActionButton(
                label: 'Get in touch',
                icon: Icons.north_east,
                onPressed: onGetInTouch,
              ),
            ],
          )
        else ...[
          ActionButton(
            label: 'Download resume',
            icon: Icons.file_download_outlined,
            primary: true,
            expand: true,
            onPressed: onDownload,
          ),
          const SizedBox(height: 12),
          ActionButton(
            label: 'Get in touch ↗',
            expand: true,
            onPressed: onGetInTouch,
          ),
        ],
      ],
    );

    final fields = const _FieldsOfPractice();

    final metadata = Container(
      width: double.infinity,
      padding: EdgeInsets.only(top: wide ? 22 : 20),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border))),
      child: wide
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('CURRENTLY   ${ResumeData.currently}',
                    style: AppText.sans(12, color: AppColors.muted)),
                Text(ResumeData.schoolsLine,
                    style: AppText.sans(12, color: AppColors.muted)),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('CURRENTLY', style: AppText.mono(10, spacing: 0.8)),
                const SizedBox(height: 12),
                Text(ResumeData.currently,
                    style: AppText.sans(13,
                        color: AppColors.muted, height: 1.65)),
                const SizedBox(height: 12),
                Text('Columbia University / The University of Texas at Austin',
                    style: AppText.sans(13,
                        color: AppColors.muted, height: 1.65)),
              ],
            ),
    );

    return Band(
      gradient: AppGradients.hero,
      padding: wide
          ? const EdgeInsets.only(top: 64, bottom: 56)
          : const EdgeInsets.only(top: 36, bottom: 36),
      child: Column(
        children: [
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 830, child: profile),
                const SizedBox(width: 72),
                Expanded(flex: 378, child: fields),
              ],
            )
          else ...[
            Align(alignment: Alignment.centerLeft, child: profile),
            const SizedBox(height: 24),
            fields,
          ],
          SizedBox(height: wide ? 42 : 24),
          metadata,
        ],
      ),
    );
  }
}

class _FieldsOfPractice extends StatelessWidget {
  const _FieldsOfPractice();

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    final rowHeight = wide ? 70.0 : null;
    return Container(
      constraints: BoxConstraints(minHeight: wide ? 350 : 0),
      padding: EdgeInsets.all(wide ? 24 : 20),
      decoration: BoxDecoration(
        color: AppColors.accentTint,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('FIELDS OF PRACTICE',
                  style: AppText.mono(10,
                      color: AppColors.accent, spacing: wide ? 0 : 0.8)),
              Text('↗',
                  style: AppText.mono(12, color: AppColors.accent, height: 1)),
            ],
          ),
          SizedBox(height: wide ? 24 : 20),
          for (var i = 0; i < ResumeData.fields.length; i++)
            Container(
              height: rowHeight,
              padding: EdgeInsets.symmetric(vertical: wide ? 0 : 16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.accentLine)),
              ),
              child: Row(
                children: [
                  Text('0${i + 1}',
                      style: AppText.mono(10,
                          color: AppColors.accent, height: 1)),
                  SizedBox(width: wide ? 16 : 14),
                  Expanded(
                    child: Text(ResumeData.fields[i],
                        style: AppText.serif(wide ? 20 : 20,
                            color: AppColors.accent)),
                  ),
                ],
              ),
            ),
          SizedBox(height: wide ? 24 : 4),
          Text('A CROSS-DISCIPLINARY PERSPECTIVE FROM RESEARCH TO APPLIED SYSTEMS',
              style: AppText.mono(wide ? 9 : 10,
                  color: AppColors.accent, spacing: wide ? 0 : 0.8)),
        ],
      ),
    );
  }
}

// ------------------------------------------------- Experience and background

class _ExperienceAndBackground extends StatelessWidget {
  const _ExperienceAndBackground(
      {required this.experienceKey, required this.backgroundKey});
  final GlobalKey experienceKey, backgroundKey;

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    final experience = _Experience(key: experienceKey);
    final background = _Background(key: backgroundKey);

    return Band(
      padding: EdgeInsets.only(bottom: wide ? 64 : 40),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 830, child: experience),
                const SizedBox(width: 72),
                Expanded(flex: 378, child: background),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [experience, const SizedBox(height: 40), background],
            ),
    );
  }
}

class _Experience extends StatelessWidget {
  const _Experience({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('01 / PROFESSIONAL EXPERIENCE'),
        SizedBox(height: wide ? 18 : 20),
        Semantics(
          header: true,
          child: Text(ResumeData.experienceHeading,
              style: AppText.serif(wide ? 28 : 26, height: 1.2)),
        ),
        SizedBox(height: wide ? 18 : 20),
        if (wide)
          Text(ResumeData.experienceNote,
              style: AppText.sans(12, color: AppColors.muted, height: 1.6))
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.accentTint,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(ResumeData.experienceNote,
                style: AppText.sans(13, color: AppColors.accent, height: 1.65)),
          ),
        SizedBox(height: wide ? 18 : 20),
        for (final e in ResumeData.experience) _ExperienceEntry(e),
      ],
    );
  }
}

class _ExperienceEntry extends StatelessWidget {
  const _ExperienceEntry(this.entry);
  final Experience entry;

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(entry.title, style: AppText.serif(wide ? 23 : 23, height: 1.18)),
        SizedBox(height: wide ? 6 : 12),
        Text(entry.company,
            style: AppText.sans(13, height: wide ? 1.4 : 1.65)),
        if (entry.team.isNotEmpty) ...[
          SizedBox(height: wide ? 6 : 0),
          Text(entry.team,
              style: AppText.sans(wide ? 12 : 13,
                  color: AppColors.muted, height: wide ? 1.4 : 1.65)),
        ],
      ],
    );
    final dates = Text(entry.dates,
        style: AppText.mono(10, height: 1.2, spacing: wide ? 0 : 0.8));

    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(top: wide ? 26 : 24, bottom: wide ? 28 : 8),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border))),
      margin: EdgeInsets.only(bottom: wide ? 0 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Expanded(child: details), dates],
            )
          else ...[
            dates,
            const SizedBox(height: 16),
            details,
          ],
          SizedBox(height: wide ? 16 : 16),
          for (final b in entry.bullets)
            Padding(
              padding: EdgeInsets.only(bottom: wide ? 10 : 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('—',
                      style: AppText.sans(wide ? 13 : 14,
                          color: AppColors.accent,
                          height: wide ? 1.7 : 1.65)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(b,
                        style: AppText.sans(wide ? 13 : 14,
                            color: AppColors.muted,
                            height: wide ? 1.75 : 1.65)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Background extends StatelessWidget {
  const _Background({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('02 / EDUCATION'),
        SizedBox(height: wide ? 22 : 20),
        for (final e in ResumeData.education) _EducationEntry(e),
        SizedBox(height: wide ? 10 : 20),
        const SectionLabel('03 / TOOLKIT'),
        SizedBox(height: wide ? 18 : 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in ResumeData.skills)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(s, style: AppText.sans(11, height: 1.2)),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Text('BEYOND THE WORK',
            style: AppText.mono(10,
                color: AppColors.accent, height: 1.2, spacing: wide ? 0 : 0.8)),
        const SizedBox(height: 10),
        Text(ResumeData.languages,
            style: AppText.sans(12, color: AppColors.muted, height: 1.7)),
        const SizedBox(height: 10),
        Text(ResumeData.interests,
            style: AppText.sans(12, color: AppColors.muted, height: 1.7)),
      ],
    );
  }
}

class _EducationEntry extends StatelessWidget {
  const _EducationEntry(this.entry);
  final Education entry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 22),
      padding: const EdgeInsets.only(bottom: 22),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(entry.school, style: AppText.serif(21, height: 1.18)),
          const SizedBox(height: 9),
          for (final l in entry.degreeLines)
            Text(l,
                style: AppText.sans(13, color: AppColors.muted, height: 1.7)),
          if (entry.note != null) ...[
            const SizedBox(height: 9),
            Text(entry.note!, style: AppText.sans(12, color: AppColors.muted)),
          ],
          const SizedBox(height: 9),
          Text(entry.gpa,
              style: AppText.mono(10, color: AppColors.accent, height: 1.2)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Leadership

class _Leadership extends StatelessWidget {
  const _Leadership();

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('04 / LEADERSHIP & SELECTED HONORS'),
        SizedBox(height: wide ? 18 : 20),
        Semantics(
          header: true,
          child: Text(ResumeData.leadershipHeading,
              style: AppText.serif(wide ? 26 : 26)),
        ),
        SizedBox(height: wide ? 28 : 20),
        for (final l in ResumeData.leadership) _LeadershipRow(l),
      ],
    );

    final right = Column(
      children: [for (final h in ResumeData.honors) _HonorRow(h)],
    );

    return Band(
      padding: EdgeInsets.only(bottom: wide ? 72 : 48),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: left),
                const SizedBox(width: 72),
                Expanded(child: Padding(
                    padding: const EdgeInsets.only(top: 38), child: right)),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [left, const SizedBox(height: 24), right],
            ),
    );
  }
}

class _LeadershipRow extends StatelessWidget {
  const _LeadershipRow(this.item);
  final Leadership item;

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    final title = Text(item.title, style: AppText.sans(13, height: 1.4));
    final dates = Text(item.dates,
        style: AppText.mono(9, height: 1.2, spacing: wide ? 0 : 0.8));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (wide)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Flexible(child: title), const SizedBox(width: 16), dates],
            )
          else ...[
            dates,
            const SizedBox(height: 8),
            title,
          ],
          const SizedBox(height: 8),
          Text(item.description,
              style: AppText.sans(12, color: AppColors.muted, height: 1.6)),
        ],
      ),
    );
  }
}

class _HonorRow extends StatelessWidget {
  const _HonorRow(this.item);
  final Honor item;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.north_east, size: 13, color: AppColors.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: AppText.sans(12, height: 1.4)),
                const SizedBox(height: 4),
                Text(item.detail,
                    style: AppText.sans(11, color: AppColors.muted, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- Contact

class _Contact extends StatelessWidget {
  const _Contact({super.key, required this.onPrivate});
  final VoidCallback onPrivate;

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('05 / CONTACT',
            style: AppText.mono(10,
                color: AppColors.darkMuted, height: 1.2, spacing: wide ? 0 : 0.8)),
        const SizedBox(height: 18),
        Semantics(
          header: true,
          child: Text(ResumeData.contactHeading,
              style: AppText.serif(wide ? 32 : 30,
                  color: AppColors.ink, height: 1.1)),
        ),
        const SizedBox(height: 18),
        TextLink(
          '${ResumeData.email} ↗',
          style: AppText.sans(14, color: AppColors.ink, height: 1.4),
          onTap: () => openLink(context, 'mailto:${ResumeData.email}'),
        ),
      ],
    );

    final detailStyle =
        AppText.sans(13, color: AppColors.darkMuted, height: 1.4);
    final right = Column(
      crossAxisAlignment: wide ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        TextLink(
          '${ResumeData.linkedIn} ↗',
          style: detailStyle.copyWith(color: AppColors.ink),
          onTap: () => openLink(context, 'https://${ResumeData.linkedIn}'),
        ),
        const SizedBox(height: 14),
        Text(ResumeData.phone, style: detailStyle),
        const SizedBox(height: 14),
        Text(ResumeData.place, style: detailStyle),
      ],
    );

    final footer = Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 22),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.darkBorder))),
      child: wide
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('REVATH SANKAR · PERSONAL RESUME',
                    style: AppText.mono(9, color: AppColors.darkMuted)),
                TextLink('Owner access · Private workspace ↗',
                    style: AppText.mono(9, color: AppColors.darkMuted),
                    onTap: onPrivate),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('REVATH SANKAR · PERSONAL RESUME',
                    style: AppText.mono(9,
                        color: AppColors.darkMuted, spacing: 0.8)),
                const SizedBox(height: 10),
                TextLink('Owner access · Private workspace ↗',
                    style: AppText.mono(9,
                        color: AppColors.darkMuted, spacing: 0.8),
                    onTap: onPrivate),
              ],
            ),
    );

    return Band(
      color: AppColors.dark,
      padding: EdgeInsets.only(top: wide ? 48 : 40, bottom: 30),
      child: Column(
        children: [
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [left, right],
            )
          else ...[
            Align(alignment: Alignment.centerLeft, child: left),
            const SizedBox(height: 28),
            Align(alignment: Alignment.centerLeft, child: right),
          ],
          SizedBox(height: wide ? 36 : 32),
          footer,
        ],
      ),
    );
  }
}
