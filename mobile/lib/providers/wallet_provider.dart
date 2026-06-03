import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../models/wallet.dart';

class WalletProvider extends ChangeNotifier {
  WalletProvider(this.api);
  final ApiClient api;

  Wallet? wallet;
  List<LedgerEntry> ledger = [];

  Future<void> load() async {
    final data = await api.get('/wallet/');
    wallet = Wallet.fromJson(data);
    notifyListeners();
  }

  Future<void> loadLedger() async {
    final data = await api.get('/wallet/ledger/');
    final results = data is Map ? (data['results'] ?? []) : data;
    ledger = (results as List).map((e) => LedgerEntry.fromJson(e)).toList();
    notifyListeners();
  }

  /// Returns the provider payment URL the app should open to complete payment.
  Future<String> startTopUp(double amount, String provider) async {
    final data = await api.post('/wallet/topup/',
        body: {'amount': amount, 'provider': provider});
    return data['payment_url'] as String;
  }
}
