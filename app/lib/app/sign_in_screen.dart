// The first screen anyone sees, so it carries the whole look: checker plate, a stencil
// name, a number plate, tyre tread, then a plain form.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../kernel/session/session.dart';
import '../kernel/state/providers.dart';
import '../kernel/ui/feedback.dart';
import '../kernel/ui/primitives/primitives.dart';
import '../kernel/ui/textures.dart';
import '../theme/recipes.dart';
import 'env.dart';

const _demoAccounts = [
  ('otieno@bodafix.test', 'Otieno', 'Owner'),
  ('brian@bodafix.test', 'Brian', 'Mechanic'),
  ('wanjiru@bodafix.test', 'Wanjiru', 'Front desk'),
];

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key, this.demoAccount});

  /// Set only by the development-only /demo-login link: sign in as this demo account.
  final String? demoAccount;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _hide = true;

  @override
  void initState() {
    super.initState();
    final demo = widget.demoAccount;
    if (Env.demo && demo != null && demo.endsWith('@bodafix.test')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _signIn(demo);
      });
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  void _signIn([String? email]) {
    if (email != null) {
      _email.text = email;
      _password.text = Env.demoPassword;
    }
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      showNote(context, 'Enter your email and password.', kind: NoteKind.problem);
      return;
    }
    FocusScope.of(context).unfocus();
    ref.read(sessionProvider.notifier).signIn(_email.text, _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final busy = session is SigningIn || session is SessionStarting;
    final failure = switch (session) {
      SignedOut(:final failure) => failure,
      NeedsCode(:final failure) => failure,
      _ => null,
    };
    final r = context.recipe;
    final t = context.tokens;

    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        CheckerPlate(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 48, 24, 36),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const NumberPlate('BODA FIX', size: 26),
                const SizedBox(height: 22),
                Semantics(
                  header: true,
                  child: Text('JOB CARDS\nFOR THE\nGARAGE FLOOR', style: r.title.copyWith(fontSize: 46, height: .95)),
                ),
                const SizedBox(height: 14),
                Text('Works with no network. Syncs when it can.',
                    style: r.body(size: 15, weight: FontWeight.w500, color: r.onBar.withValues(alpha: .88))),
              ]),
            ),
          ),
        ),
        const TreadBand(),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
          child: session is NeedsCode ? _codeForm(session, busy) : _passwordForm(busy),
        ),
        if (failure != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Semantics(
              liveRegion: true,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.error_rounded, color: t.danger, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(failureText(failure), style: r.body(weight: FontWeight.w600, color: t.danger))),
              ]),
            ),
          ),
        if (Env.demo && session is! NeedsCode)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 40),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('DEMO GARAGE  ·  OTIENO MOTORS', style: r.figure(16, color: t.mutedForeground)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (email, name, role) in _demoAccounts)
                  ActionChip(
                    avatar: const Icon(Icons.badge_rounded, size: 18),
                    label: Text('$name  ·  $role'),
                    onPressed: busy ? null : () => _signIn(email),
                  ),
              ]),
            ]),
          ),
      ]),
    );
  }

  Widget _passwordForm(bool busy) => AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('SIGN IN', style: context.recipe.figure(28)),
          const SizedBox(height: 18),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.alternate_email_rounded)),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _password,
            obscureText: _hide,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _signIn(),
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_rounded),
              suffixIcon: IconButton(
                tooltip: _hide ? 'Show password' : 'Hide password',
                icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                onPressed: () => setState(() => _hide = !_hide),
              ),
            ),
          ),
          const SizedBox(height: 22),
          PlateButton(
            label: busy ? 'Signing in...' : 'Sign in',
            icon: Icons.login_rounded,
            onPressed: busy ? null : _signIn,
          ),
        ]),
      );

  Widget _codeForm(NeedsCode session, bool busy) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('CHECK YOUR EMAIL', style: context.recipe.figure(28)),
        const SizedBox(height: 8),
        Text('We sent a 6-digit code to ${session.email}.', style: context.recipe.body()),
        const SizedBox(height: 18),
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          autofillHints: const [AutofillHints.oneTimeCode],
          style: context.recipe.figure(32).copyWith(letterSpacing: 12),
          textAlign: TextAlign.center,
          decoration: const InputDecoration(counterText: '', hintText: '000000'),
          onSubmitted: (_) => ref.read(sessionProvider.notifier).verify(_code.text),
        ),
        const SizedBox(height: 22),
        PlateButton(
          label: busy ? 'Checking...' : 'Confirm',
          icon: Icons.verified_rounded,
          onPressed: busy ? null : () => ref.read(sessionProvider.notifier).verify(_code.text),
        ),
      ]);
}
