import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user.dart';
import '../providers/jobs_provider.dart';

class PostJobScreen extends StatefulWidget {
  const PostJobScreen({super.key});
  @override
  State<PostJobScreen> createState() => _PostJobScreenState();
}

class _PostJobScreenState extends State<PostJobScreen> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _city = TextEditingController(text: 'Tashkent');
  final _district = TextEditingController();
  final _address = TextEditingController();
  int _days = 1;
  Category? _category;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<JobsProvider>().loadCategories();
    });
  }

  Future<void> _submit() async {
    if (_title.text.trim().isEmpty || _category == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Title and category are required.')));
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<JobsProvider>().postJob(
            title: _title.text.trim(),
            description: _desc.text.trim(),
            categoryId: _category!.id,
            city: _city.text.trim(),
            district: _district.text.trim(),
            address: _address.text.trim(),
            days: _days,
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cats = context.watch<JobsProvider>().categories;
    return Scaffold(
      appBar: AppBar(title: const Text('Post a job')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title')),
          const SizedBox(height: 12),
          DropdownButtonFormField<Category>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Category'),
            items: cats
                .map((c) =>
                    DropdownMenuItem(value: c, child: Text(c.name)))
                .toList(),
            onChanged: (c) => setState(() => _category = c),
          ),
          const SizedBox(height: 12),
          TextField(
              controller: _desc,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description')),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: TextField(
                    controller: _city,
                    decoration: const InputDecoration(labelText: 'City'))),
            const SizedBox(width: 12),
            Expanded(
                child: TextField(
                    controller: _district,
                    decoration:
                        const InputDecoration(labelText: 'District'))),
          ]),
          const SizedBox(height: 12),
          TextField(
              controller: _address,
              decoration: const InputDecoration(
                  labelText: 'Address (shown only to the hired worker)')),
          const SizedBox(height: 16),
          Row(
            children: [
              const Text('Days:'),
              const SizedBox(width: 12),
              IconButton.filledTonal(
                  onPressed: _days > 1
                      ? () => setState(() => _days--)
                      : null,
                  icon: const Icon(Icons.remove)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('$_days',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              IconButton.filledTonal(
                  onPressed: () => setState(() => _days++),
                  icon: const Icon(Icons.add)),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Post job'),
          ),
        ],
      ),
    );
  }
}
