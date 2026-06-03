import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../core/token_store.dart';
import '../models/user.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider(this.api, this.tokens);
  final ApiClient api;
  final TokenStore tokens;

  AppUser? user;
  bool loading = true;

  bool get isAuthenticated => user != null;

  /// Called on app start: load saved tokens and fetch the current user.
  Future<void> bootstrap() async {
    await tokens.load();
    if (tokens.hasToken) {
      try {
        final data = await api.get('/me/');
        user = AppUser.fromJson(data);
      } catch (_) {
        await tokens.clear();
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

  Future<void> register({
    required String phone,
    required String password,
    required String role,
    String firstName = '',
  }) async {
    final data = await api.post('/auth/register/', body: {
      'phone': phone,
      'password': password,
      'role': role,
      'first_name': firstName,
    });
    await tokens.save(access: data['access'], refresh: data['refresh']);
    user = AppUser.fromJson(data['user']);
    notifyListeners();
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

  /// Worker: run myID verification (stub on the backend for now).
  Future<void> verifyMyId() async {
    await api.post('/me/verify-myid/', body: {'code': 'dev'});
    await refreshUser();
  }

  Future<void> logout() async {
    await tokens.clear();
    user = null;
    notifyListeners();
  }
}
