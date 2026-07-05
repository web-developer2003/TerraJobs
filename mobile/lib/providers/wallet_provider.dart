import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../models/wallet.dart';

class WalletProvider extends ChangeNotifier {
  WalletProvider(this.api);
  final ApiClient api;

  Wallet? wallet; // stays null until the first successful load — no fake zero
  List<LedgerEntry> ledger = [];

  bool _loading = false;
  bool _ledgerLoading = false;
  String? _error;
  String? _ledgerError;

  bool get loading => _loading;
  bool get ledgerLoading => _ledgerLoading;

  /// Error from the last [load] (wallet balance) attempt.
  String? get error => _error;

  /// Error from the last [loadLedger] attempt — separate channel so a failed
  /// history fetch can't masquerade as a wallet-balance failure (and vice
  /// versa).
  String? get ledgerError => _ledgerError;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final data = await api.get('/wallet/');
      wallet = Wallet.fromJson(data);
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> loadLedger() async {
    _ledgerLoading = true;
    _ledgerError = null;
    notifyListeners();
    try {
      final data = await api.get('/wallet/ledger/');
      final results = data is Map ? (data['results'] ?? []) : data;
      ledger = (results as List).map((e) => LedgerEntry.fromJson(e)).toList();
    } on ApiException catch (e) {
      _ledgerError = e.message;
    } finally {
      _ledgerLoading = false;
      notifyListeners();
    }
  }

  /// Returns the provider payment URL the app should open to complete payment.
  Future<String> startTopUp(double amount, String provider) async {
    final data = await api.post('/wallet/topup/',
        body: {'amount': amount, 'provider': provider});
    return data['payment_url'] as String;
  }
}
