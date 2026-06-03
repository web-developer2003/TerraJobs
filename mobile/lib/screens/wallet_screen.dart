import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../providers/wallet_provider.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final w = context.read<WalletProvider>();
    await w.load();
    await w.loadLedger();
  }

  Future<void> _topUp() async {
    final wallet = context.read<WalletProvider>();
    final amount = await showDialog<double>(
      context: context,
      builder: (_) => const _TopUpDialog(),
    );
    if (amount == null) return;
    try {
      final url = await wallet.startTopUp(amount, 'click');
      if (mounted) {
        // In production: open `url` in a browser/WebView to complete payment,
        // then the provider callback credits the wallet.
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Open payment: $url')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wp = context.watch<WalletProvider>();
    final w = wp.wallet;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Wallet')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: [scheme.primary, scheme.tertiary]),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Available balance',
                      style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 6),
                  Text(formatSom(w?.available ?? 0),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  Text('Reserved for active jobs: ${formatSom(w?.reserved ?? 0)}',
                      style: const TextStyle(color: Colors.white70)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _topUp,
              icon: const Icon(Icons.add),
              label: const Text('Top up'),
            ),
            const SizedBox(height: 24),
            const Text('Transaction history',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            ...wp.ledger.map((e) => ListTile(
                  dense: true,
                  leading: Icon(_iconFor(e.type)),
                  title: Text(_label(e.type)),
                  subtitle: Text(e.note),
                  trailing: Text(formatSom(e.amount)),
                )),
          ],
        ),
      ),
    );
  }

  IconData _iconFor(String type) => switch (type) {
        'topup' => Icons.arrow_downward,
        'reserve' => Icons.lock_outline,
        'capture' => Icons.arrow_upward,
        'release' => Icons.lock_open,
        _ => Icons.swap_horiz,
      };

  String _label(String type) => switch (type) {
        'topup' => 'Top-up',
        'reserve' => 'Commission held',
        'capture' => 'Commission charged',
        'release' => 'Commission released',
        'refund' => 'Refund',
        _ => type,
      };
}

class _TopUpDialog extends StatefulWidget {
  const _TopUpDialog();
  @override
  State<_TopUpDialog> createState() => _TopUpDialogState();
}

class _TopUpDialogState extends State<_TopUpDialog> {
  final _controller = TextEditingController(text: '50000');
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Top up wallet'),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: "Amount (so'm)"),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(
              context, double.tryParse(_controller.text) ?? 0),
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
