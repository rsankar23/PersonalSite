import 'package:flutter/material.dart';

import '../state/workspace_state.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import 'workspace_shell.dart';
import 'ws_widgets.dart';

/// Simulated owner sign-in. No credentials leave the device; any well-formed
/// email with a non-empty password is accepted.
class SignInPage extends StatefulWidget {
  const SignInPage({super.key});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _email = TextEditingController(text: 'revathsankar@outlook.com');
  final _password = TextEditingController(text: 'workspace-demo');
  bool _obscure = true;
  bool _remember = true;
  bool _busy = false;
  bool _error = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final state = WorkspaceScope.read(context);
    setState(() {
      _busy = true;
      _error = false;
    });
    final ok = await state.signIn(_email.text, _password.text);
    if (!mounted) return;
    if (ok) {
      goTo(context, Routes.overview);
    } else {
      setState(() {
        _busy = false;
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    final intro = _Intro(wide: wide);
    final form = _Form(
      wide: wide,
      email: _email,
      password: _password,
      obscure: _obscure,
      remember: _remember,
      busy: _busy,
      error: _error,
      onToggleObscure: () => setState(() => _obscure = !_obscure),
      onRemember: (v) => setState(() => _remember = v),
      onSubmit: _submit,
      onChanged: () {
        if (_error) setState(() => _error = false);
      },
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  Expanded(flex: 640, child: intro),
                  Expanded(flex: 800, child: form),
                ],
              )
            : SingleChildScrollView(
                child: Column(
                  children: [
                    const _MobileBrand(),
                    form,
                    intro,
                  ],
                ),
              ),
      ),
    );
  }
}

class _MobileBrand extends StatelessWidget {
  const _MobileBrand();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: AppGradients.hero),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      child: const _BrandRow(),
    );
  }
}

class _BrandRow extends StatelessWidget {
  const _BrandRow();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text('rs.',
            style: AppText.serif(36, color: AppColors.ink, height: 1)),
        const SizedBox(width: 18),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Revath Sankar',
                style:
                    AppText.sans(14, color: AppColors.ink, height: 1.2)),
            const SizedBox(height: 5),
            MonoLabel('PRIVATE WORKSPACE', color: AppColors.darkMuted),
          ],
        ),
      ],
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final stages = ['Plan →', 'Draft →', 'Review ✓'];
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (wide) ...[const _BrandRow(), const SizedBox(height: 56)],
        Padding(
          padding: EdgeInsets.only(top: wide ? 40 : 0),
          child: MonoLabel('THOUGHTFUL INPUT. INTENTIONAL OUTPUT.',
              color: AppColors.darkMuted),
        ),
        const SizedBox(height: 26),
        Text('A place for work in progress.',
            style: AppText.serif(wide ? 56 : 32,
                color: AppColors.ink, height: wide ? 1.04 : 1.1)),
        const SizedBox(height: 26),
        Text(
          'Plan the next idea. Shape a draft. Review what your agents create. A personal workspace, with you in control.',
          style: AppText.sans(wide ? 15 : 14,
              color: AppColors.darkMuted, height: wide ? 1.8 : 1.65),
        ),
        const SizedBox(height: 56),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 26),
          decoration: const BoxDecoration(
            border: Border.symmetric(
                horizontal: BorderSide(color: AppColors.darkBorder)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < stages.length; i++)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MonoLabel('0${i + 1}', color: AppColors.darkMuted),
                        const SizedBox(height: 12),
                        Text(stages[i],
                            style: AppText.serif(wide ? 24 : 22,
                                color: AppColors.ink, height: 1.1)),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Text('Agents do the groundwork. You make the call.',
                  style: AppText.sans(12, color: AppColors.darkMuted)),
            ],
          ),
        ),
        SizedBox(height: wide ? 0 : 24),
        if (wide) const Spacer() else const SizedBox.shrink(),
        MonoLabel('OWNER ACCESS ONLY', color: AppColors.darkMuted),
        const SizedBox(height: 10),
        Text('The public resume is always available without signing in.',
            style: AppText.sans(12, color: AppColors.darkMuted, height: 1.6)),
      ],
    );

    final padding = EdgeInsets.fromLTRB(
        wide ? 64 : 22, wide ? 48 : 36, wide ? 64 : 22, wide ? 44 : 36);

    if (!wide) {
      return Container(
        decoration: const BoxDecoration(gradient: AppGradients.hero),
        width: double.infinity,
        padding: padding,
        child: content,
      );
    }

    // Wide: fill the viewport height, but scroll if the content is taller.
    return Container(
      decoration: const BoxDecoration(gradient: AppGradients.hero),
      child: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight),
            child: IntrinsicHeight(
              child: Padding(padding: padding, child: content),
            ),
          ),
        ),
      ),
    );
  }
}

class _Form extends StatelessWidget {
  const _Form({
    required this.wide,
    required this.email,
    required this.password,
    required this.obscure,
    required this.remember,
    required this.busy,
    required this.error,
    required this.onToggleObscure,
    required this.onRemember,
    required this.onSubmit,
    required this.onChanged,
  });

  final bool wide;
  final TextEditingController email, password;
  final bool obscure, remember, busy, error;
  final VoidCallback onToggleObscure, onSubmit, onChanged;
  final ValueChanged<bool> onRemember;

  @override
  Widget build(BuildContext context) {
    final pad = wide ? 72.0 : 22.0;

    final card = Padding(
      padding: EdgeInsets.fromLTRB(wide ? 48 : 0, wide ? 68 : 24, wide ? 48 : 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MonoLabel('WELCOME BACK, REVATH', color: AppColors.accent),
          const SizedBox(height: 14),
          Semantics(
            header: true,
            child: Text('Sign in to your workspace.',
                style: AppText.serif(wide ? 42 : 34, height: 1.1)),
          ),
          const SizedBox(height: 14),
          Text(
            'Manage your Medium agent, YouTube workflow and personal task list.',
            style: AppText.sans(14, color: AppColors.muted, height: 1.7),
          ),
          const SizedBox(height: 32),
          const FieldLabel('Email address'),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.username],
            style: AppText.sans(14, height: 1.2),
            decoration: wsInput(error: error),
            onChanged: (_) => onChanged(),
            onSubmitted: (_) => onSubmit(),
          ),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Password', style: AppText.sans(12, height: 1.2)),
              TextLink('Forgot password?',
                  style: AppText.sans(12, color: AppColors.accent, height: 1.2),
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text(
                              'Demo only. Password reset is not available.')))),
            ],
          ),
          const SizedBox(height: 9),
          TextField(
            controller: password,
            obscureText: obscure,
            autofillHints: const [AutofillHints.password],
            style: AppText.sans(14, height: 1.2),
            decoration: wsInput(error: error).copyWith(
              suffixIcon: IconButton(
                tooltip: obscure ? 'Show password' : 'Hide password',
                onPressed: onToggleObscure,
                icon: Icon(
                    obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                    color: AppColors.muted),
              ),
            ),
            onChanged: (_) => onChanged(),
            onSubmitted: (_) => onSubmit(),
          ),
          if (error) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(
                'Email or password is incorrect. Check your details and try again.',
                style: AppText.sans(11, color: AppColors.errorText, height: 1.4),
              ),
            ),
          ],
          const SizedBox(height: 18),
          WsCheckbox(
            value: remember,
            onChanged: onRemember,
            label: 'Keep me signed in on this device',
            labelStyle: AppText.sans(12, color: AppColors.muted, height: 1.3),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: Material(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: busy ? null : onSubmit,
                child: Center(
                  child: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppColors.onAccent))
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(error ? 'Try again' : 'Sign in',
                                style: AppText.sans(14,
                                    color: AppColors.onAccent, height: 1.2)),
                            const SizedBox(width: 12),
                            const Icon(Icons.arrow_forward,
                                size: 17, color: AppColors.onAccent),
                          ],
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 26),
          const InfoBar(
            'This workspace is for the site owner only. There is no visitor registration.',
            icon: Icons.lock_outline,
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(pad, wide ? 48 : 0, pad, wide ? 44 : 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (wide)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _back(context),
                const StatusPill('Private access'),
              ],
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _back(context),
                  const StatusPill('Private access'),
                ],
              ),
            ),
          card,
          SizedBox(height: wide ? 40 : 28),
          if (wide) const SizedBox(height: 24),
          Center(
            child: Column(
              children: [
                MonoLabel(
                  error
                      ? 'STATIC DEMO · SIMULATED SIGN-IN ERROR'
                      : 'STATIC DEMO · NO LIVE AUTHENTICATION',
                ),
                const SizedBox(height: 6),
                Text('No credentials are collected or sent anywhere.',
                    style: AppText.sans(11, color: AppColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _back(BuildContext context) => TextLink(
        '← Back to public resume',
        style: AppText.sans(12, color: AppColors.muted, height: 1.2),
        onTap: () => goTo(context, Routes.home),
      );
}
