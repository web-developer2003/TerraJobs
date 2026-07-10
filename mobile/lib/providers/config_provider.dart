import 'package:flutter/foundation.dart';

import '../core/api_client.dart';

/// App-wide trust config (LOCKED contract #1 — Phase F): `GET /api/config/`
/// -> `{"proof_required", "rating_required"}`, backed by a singleton
/// `AppSettings` row on the backend (defaults both `true`).
///
/// Read-mostly and intentionally simple: [refresh] tolerates ANY failure
/// (network, timeout, malformed body) and just keeps whatever value it had
/// before — the safe default is `true` for both flags, so a refresh that
/// never runs (or fails) still gets the stricter, "mandatory" behavior
/// rather than silently relaxing it.
class ConfigProvider extends ChangeNotifier {
  ConfigProvider(this.api);
  final ApiClient api;

  bool proofRequired = true;
  bool ratingRequired = true;

  Future<void> refresh() async {
    try {
      final data = await api.get('/config/');
      if (data is Map) {
        if (data['proof_required'] is bool) {
          proofRequired = data['proof_required'] as bool;
        }
        if (data['rating_required'] is bool) {
          ratingRequired = data['rating_required'] as bool;
        }
        notifyListeners();
      }
    } catch (_) {
      // Config is advisory — a failed/unreachable fetch must never block
      // login or app boot. Keep the previous (or default) values.
    }
  }
}
