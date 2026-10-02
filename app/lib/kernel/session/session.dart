// Who is signed in, to which garage, with which role. A small state machine: every
// screen reads the state; only this notifier changes it.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../contract/meta.dart';
import '../result.dart';
import '../state/providers.dart';

class Membership {
  const Membership(this.id, this.tenant, this.garage, this.role, this.displayName);
  final String id;
  final String tenant;
  final String garage;
  final String role;
  final String displayName;

  static Membership fromJson(Map<String, Object?> j) => Membership(
      j['id']! as String, j['tenant']! as String, j['name']! as String, j['role']! as String, j['displayName']! as String);
}

sealed class SessionState {
  const SessionState();
}

final class SessionStarting extends SessionState {
  const SessionStarting();
}

final class SignedOut extends SessionState {
  const SignedOut([this.failure]);
  final AppFailure? failure;
}

final class SigningIn extends SessionState {
  const SigningIn();
}

final class NeedsCode extends SessionState {
  const NeedsCode(this.challenge, this.email, [this.failure]);
  final String challenge;
  final String email;
  final AppFailure? failure;
}

final class SignedIn extends SessionState {
  const SignedIn(this.email, this.member);
  final String email;
  final Membership member;

  RoleMeta? get role => Contract.current.roles[member.role];

  /// The same question the backend asks, answered from the contract's policy table.
  /// Used only to decide what to SHOW; the server still decides what is allowed.
  bool can(String permission) => role?.has(permission) ?? false;
}

class SessionNotifier extends Notifier<SessionState> {
  @override
  SessionState build() {
    final rt = ref.watch(runtimeProvider);
    void onSignedOut() => state = const SignedOut(AppFailure(FailureCode.unauthenticated, 'Please sign in again.'));
    rt.signedOut.addListener(onSignedOut);
    ref.onDispose(() => rt.signedOut.removeListener(onSignedOut));
    unawaited(_restore());
    return const SessionStarting();
  }

  Future<void> _restore() async {
    final rt = ref.read(runtimeProvider);
    final cached = await rt.tokens.me();
    if (cached == null || await rt.tokens.refresh() == null) {
      state = const SignedOut();
      return;
    }
    _enter(jsonDecode(cached) as Map<String, dynamic>); // open straight away, even offline
    final fresh = await rt.api.me();
    if (fresh case Ok(:final value)) {
      await rt.tokens.saveMe(jsonEncode(value));
      _enter(value);
    }
  }

  Future<void> signIn(String email, String password) async {
    final rt = ref.read(runtimeProvider);
    state = const SigningIn();
    final result = await rt.api.signIn(email.trim().toLowerCase(), password);
    await _afterAuth(result, email);
  }

  Future<void> verify(String code) async {
    final current = state;
    if (current is! NeedsCode) return;
    final rt = ref.read(runtimeProvider);
    state = const SigningIn();
    final result = await rt.api.verify(current.challenge, code.trim());
    if (result is Err<Map<String, Object?>>) {
      state = NeedsCode(current.challenge, current.email, result.failure);
      return;
    }
    await _afterAuth(result, current.email);
  }

  Future<void> _afterAuth(Result<Map<String, Object?>> result, String email) async {
    final rt = ref.read(runtimeProvider);
    switch (result) {
      case Err(:final failure):
        state = SignedOut(failure);
      case Ok(:final value) when value['status'] == 'verify':
        state = NeedsCode(value['challenge']! as String, email);
      case Ok(:final value):
        await rt.tokens.save(access: value['access']! as String, refresh: value['refresh']! as String);
        final me = await rt.api.me();
        switch (me) {
          case Ok(value: final who):
            await rt.tokens.saveMe(jsonEncode(who));
            _enter(who);
          case Err(:final failure):
            state = SignedOut(failure);
        }
    }
  }

  void _enter(Map<String, Object?> me) {
    final rt = ref.read(runtimeProvider);
    final memberships = [for (final m in (me['memberships']! as List)) Membership.fromJson((m as Map).cast<String, Object?>())];
    if (memberships.isEmpty) {
      state = const SignedOut(AppFailure(FailureCode.forbidden, 'This account is not part of any garage yet.'));
      return;
    }
    final member = memberships.first;
    rt.api.tenant = member.tenant;
    final signedIn = SignedIn(me['email']! as String, member);
    state = signedIn;
    rt.kick();
    rt.goLive(member.tenant, [
      for (final m in Contract.current.models.values)
        if (m.topic != null && signedIn.can('${m.key}.list')) m.key,
    ]);
  }

  /// Signing out deletes everything on this phone, including changes not yet sent.
  Future<void> signOut() async {
    final rt = ref.read(runtimeProvider);
    rt.realtime.stop();
    await rt.api.signOut();
    await rt.store.clearAll();
    rt.api.tenant = null;
    state = const SignedOut();
  }
}
