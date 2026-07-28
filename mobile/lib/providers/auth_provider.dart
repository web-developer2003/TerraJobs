import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../core/token_store.dart';
import '../models/user.dart';

/// The requested phone number already belongs to another account.
///
/// ApiException is a sealed hierarchy owned by api_exception.dart, so this
/// domain-level failure is a plain Exception rather than a subtype of it.
class PhoneInUseException implements Exception {
  const PhoneInUseException();

  @override
  String toString() => 'PhoneInUseException: phone already in use';
}

class AuthProvider extends ChangeNotifier {
  AuthProvider(this.api, this.tokens) {
    _authFailSub = api.authFailures.listen((_) => _onSessionDead());
  }

  final ApiClient api;
  final TokenStore tokens;
  late final StreamSubscription<void> _authFailSub;

  AppUser? user;
  bool loading = true;

  /// Teardown hook run before tokens are cleared on logout / dead session:
  /// unregister push, disconnect realtime, stop polling. Wired in main.dart
  /// (AuthProvider cannot depend on NotificationsProvider directly).
  Future<void> Function()? beforeLogout;

  bool get isAuthenticated => user != null;

  /// Called on app start: load saved tokens and fetch the current user.
  Future<void> bootstrap() async {
    await tokens.load();
    if (tokens.hasToken) {
      try {
        final data = await api.get('/me/');
        user = AppUser.fromJson(data);
      } on AuthException {
        // Session is genuinely dead — ApiClient already cleared the tokens.
      } catch (_) {
        // Transient network/server problem on cold start: keep the tokens
        // so the next launch can try again; show the login screen for now.
      }
    }
    loading = false;
    notifyListeners();
  }

  Future<void> login(String phone, String password) async {
    final data = await api.post('/auth/login/',
        body: {'phone': phone, 'password': password});
    await tokens.save(access: data['access'], refresh: data['refresh']);
    user = AppUser.fromJson(data['user']);
    notifyListeners();
  }

  /// Register an account. It is created INACTIVE and a 6-digit code is emailed;
  /// no tokens are issued until [verifyEmail] confirms the code.
  Future<void> register({
    required String phone,
    required String email,
    required String password,
    required String role,
    String firstName = '',
  }) async {
    await api.post('/auth/register/', body: {
      'phone': phone,
      'email': email,
      'password': password,
      'role': role,
      'first_name': firstName,
    });
  }

  /// Confirm the emailed code -> activates the account, stores tokens, logs in.
  Future<void> verifyEmail({
    required String phone,
    required String code,
  }) async {
    final data = await api.post('/auth/verify-email/',
        body: {'phone': phone, 'code': code});
    await tokens.save(access: data['access'], refresh: data['refresh']);
    user = AppUser.fromJson(data['user']);
    notifyListeners();
  }

  /// Ask the backend to re-send the verification code (60s cooldown server-side).
  Future<void> resendCode(String phone) async {
    await api.post('/auth/resend-code/', body: {'phone': phone});
  }

  Future<void> refreshUser() async {
    final data = await api.get('/me/');
    user = AppUser.fromJson(data);
    notifyListeners();
  }

  /// Worker: update daily rate / profile.
  Future<void> updateWorkerProfile(Map<String, dynamic> body) async {
    await api.patch('/me/worker-profile/', body: body);
    await refreshUser();
  }

  /// Update the current user's name. PATCHes only the fields that were
  /// passed (both roles). The response is the updated UserSerializer.
  Future<void> updateMe({String? firstName, String? lastName}) async {
    final body = <String, dynamic>{
      if (firstName != null) 'first_name': firstName,
      if (lastName != null) 'last_name': lastName,
    };
    if (body.isEmpty) return;
    final data = await api.patch('/me/', body: body);
    if (data is Map<String, dynamic>) user = AppUser.fromJson(data);
    notifyListeners();
  }

  /// Change the current user's password from inside the session
  /// (contract #6). The backend does NOT invalidate the existing JWTs, so no
  /// re-login is needed. Errors propagate untouched — the UI maps the 400s
  /// (wrong current password / weak new password) to localized copy.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final data = await api.post('/me/change-password/', body: {
      'current_password': currentPassword,
      'new_password': newPassword,
    });
    // The server revokes every outstanding refresh token on a password change
    // (so a stolen one can't outlive it) and hands back a fresh pair for the
    // caller. Storing it is NOT optional: keeping the old refresh token would
    // silently log this device out as soon as the access token expires.
    if (data is Map && data['access'] != null && data['refresh'] != null) {
      await tokens.save(
        access: '${data['access']}',
        refresh: '${data['refresh']}',
      );
    }
  }

  /// Change the current user's phone number (contract #7). `phone` is unique
  /// server-side, so a collision comes back as a DRF 400 on the `phone`
  /// field — that one case is remapped to [PhoneInUseException] so the UI can
  /// show a specific message without parsing English server strings.
  Future<void> updatePhone({required String phone}) async {
    try {
      final data = await api.patch('/me/', body: {'phone': phone});
      final current = user;
      if (data is Map<String, dynamic>) {
        user = AppUser.fromJson(data);
      } else if (current != null) {
        // Defensive: a 204-style response still has to move the UI forward.
        user = AppUser(
          id: current.id,
          phone: phone,
          role: current.role,
          firstName: current.firstName,
          lastName: current.lastName,
          avatarUrl: current.avatarUrl,
          workerProfile: current.workerProfile,
          hirerProfile: current.hirerProfile,
        );
      }
      notifyListeners();
    } on ValidationException catch (e) {
      if (e.fieldErrors.containsKey('phone')) throw const PhoneInUseException();
      rethrow;
    }
  }

  /// Upload a new profile avatar (multipart, field name `image`). The backend
  /// returns the updated UserSerializer carrying the new absolute avatar URL.
  Future<void> uploadAvatar(XFile image) async {
    final data = await api.uploadFiles('/me/avatar/', [image], field: 'image');
    if (data is Map<String, dynamic>) user = AppUser.fromJson(data);
    notifyListeners();
  }

  /// Remove the current avatar. The backend may return the updated user or an
  /// empty 204 — handle both, falling back to clearing the field in memory.
  Future<void> removeAvatar() async {
    final data = await api.delete('/me/avatar/');
    if (data is Map<String, dynamic>) {
      user = AppUser.fromJson(data);
    } else {
      user = user?.copyWith(clearAvatar: true);
    }
    notifyListeners();
  }

  /// Worker: run myID verification (stub on the backend for now).
  Future<void> verifyMyId() async {
    await api.post('/me/verify-myid/', body: {'code': 'dev'});
    await refreshUser();
  }

  /// Full logout choreography: teardown (push unregister, realtime
  /// disconnect, polling stop) FIRST, then clear tokens, then notify.
  Future<void> logout() async {
    await _teardown();
    await tokens.clear();
    user = null;
    notifyListeners();
  }

  /// The refresh token was rejected server-side. ApiClient has already
  /// cleared the tokens; mirror that in UI state and stop background work.
  Future<void> _onSessionDead() async {
    if (user == null) return;
    await _teardown();
    user = null;
    loading = false;
    notifyListeners();
  }

  Future<void> _teardown() async {
    try {
      await beforeLogout?.call();
    } catch (e) {
      if (kDebugMode) debugPrint('[Auth] logout teardown failed: $e');
    }
  }

  @override
  void dispose() {
    _authFailSub.cancel();
    super.dispose();
  }
}
