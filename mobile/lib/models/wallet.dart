class Wallet {
  Wallet({
    required this.available,
    required this.reserved,
    required this.total,
    required this.meetsMinimum,
  });
  final double available;
  final double reserved;
  final double total;
  final bool meetsMinimum;

  @override
  String toString() =>
      'Wallet(available=$available reserved=$reserved total=$total)';

  factory Wallet.fromJson(Map<String, dynamic> j) => Wallet(
        available: double.tryParse('${j['available']}') ?? 0,
        reserved: double.tryParse('${j['reserved']}') ?? 0,
        total: double.tryParse('${j['total']}') ?? 0,
        meetsMinimum: j['meets_minimum'] ?? false,
      );
}

class LedgerEntry {
  LedgerEntry({
    required this.id,
    required this.type,
    required this.amount,
    required this.note,
    required this.createdAt,
  });
  final int id;
  final String type;
  final double amount;
  final String note;
  final String createdAt;

  factory LedgerEntry.fromJson(Map<String, dynamic> j) => LedgerEntry(
        id: j['id'],
        type: j['entry_type'] ?? '',
        amount: double.tryParse('${j['amount']}') ?? 0,
        note: j['note'] ?? '',
        createdAt: j['created_at'] ?? '',
      );
}
