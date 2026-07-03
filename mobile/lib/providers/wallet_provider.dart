import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../models/wallet.dart';

class WalletProvider extends ChangeNotifier {
  WalletProvider(this.api);
  final ApiClient api;

  Wallet? wallet; // stays null until the first successful load — no fake zero
  List<LedgerEntry> ledger = [];

  bool _loading = false;
  String? _error;

  bool get loading => _loading;
  String? get error => _error;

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
    try {
      final data = await api.get('/wallet/ledger/');
      final results = data is Map ? (data['results'] ?? []) : data;
      ledger = (results as List).map((e) => LedgerEntry.fromJson(e)).toList();
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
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
