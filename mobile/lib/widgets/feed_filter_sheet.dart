import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/gen/app_localizations.dart';
import '../models/user.dart';
import '../ui/app_theme.dart';
import '../ui/components/app_button.dart';
import '../ui/tokens.dart';

/// Immutable snapshot of the Find Work feed filters (Task GM-A2 #8).
/// Empty = today's unfiltered feed.
class FeedFilters {
  const FeedFilters({
    this.category,
    this.minPrice,
    this.maxPrice,
    this.days,
    this.search,
    this.ordering,
  });

  final Category? category;
  final int? minPrice;
  final int? maxPrice;
  final int? days;
  final String? search;

  /// One of the backend-allowed ordering tokens (contract #2), or null for the
  /// default `-created_at`.
  final String? ordering;

  static const FeedFilters none = FeedFilters();

  /// Ordering tokens honored by `GET /jobs/?ordering=` (contract #2).
  static const String orderNewest = '-created_at';
  static const String orderPriceHigh = '-estimated_budget';
  static const String orderPriceLow = 'estimated_budget';

  bool get isActive =>
      category != null ||
      minPrice != null ||
      maxPrice != null ||
      days != null ||
      (search != null && search!.isNotEmpty) ||
      (ordering != null && ordering!.isNotEmpty);
}

/// Opens the Find Work filter sheet and resolves to the chosen [FeedFilters]
/// (Apply → the edited set; Reset → [FeedFilters.none]; dismissed → null).
Future<FeedFilters?> showFeedFilterSheet(
  BuildContext context, {
  required List<Category> categories,
  required FeedFilters initial,
}) {
  return showModalBottomSheet<FeedFilters>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => FeedFilterSheet(
      initial: initial,
      categories: categories,
      onApply: (f) => Navigator.of(ctx).pop(f),
      onReset: () => Navigator.of(ctx).pop(FeedFilters.none),
    ),
  );
}

/// The filter form itself. Kept separate from [showFeedFilterSheet] so it can
/// be pumped directly in widget tests.
class FeedFilterSheet extends StatefulWidget {
  const FeedFilterSheet({
    super.key,
    required this.initial,
    required this.categories,
    required this.onApply,
    required this.onReset,
  });

  final FeedFilters initial;
  final List<Category> categories;
  final ValueChanged<FeedFilters> onApply;
  final VoidCallback onReset;

  @override
  State<FeedFilterSheet> createState() => _FeedFilterSheetState();
}

class _FeedFilterSheetState extends State<FeedFilterSheet> {
  late final TextEditingController _search;
  late final TextEditingController _min;
  late final TextEditingController _max;
  late final TextEditingController _days;
  Category? _category;
  String? _ordering;

  @override
  void initState() {
    super.initState();
    final f = widget.initial;
    _search = TextEditingController(text: f.search ?? '');
    _min = TextEditingController(text: f.minPrice?.toString() ?? '');
    _max = TextEditingController(text: f.maxPrice?.toString() ?? '');
    _days = TextEditingController(text: f.days?.toString() ?? '');
    _category = f.category;
    _ordering = f.ordering;
  }

  @override
  void dispose() {
    _search.dispose();
    _min.dispose();
    _max.dispose();
    _days.dispose();
    super.dispose();
  }

  int? _asInt(TextEditingController c) {
    final v = c.text.trim();
    if (v.isEmpty) return null;
    return int.tryParse(v);
  }

  void _apply() {
    final search = _search.text.trim();
    widget.onApply(FeedFilters(
      category: _category,
      minPrice: _asInt(_min),
      maxPrice: _asInt(_max),
      days: _asInt(_days),
      search: search.isEmpty ? null : search,
      ordering: _ordering,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: BoxDecoration(
        color: t.surfaceStrong,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: t.border),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Grab handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: t.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(loc.filterTitle,
                style: AppTheme.text(
                    size: 18, weight: 800, color: t.textPrimary)),
            const SizedBox(height: 16),

            // Search
            _Label(loc.filterSearch),
            const SizedBox(height: 6),
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: _inputDecoration(t, hint: loc.filterSearch)
                  .copyWith(prefixIcon: Icon(Icons.search, color: t.textMuted)),
            ),
            const SizedBox(height: 16),

            // Price range
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Label(loc.filterPriceMin),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _min,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: _inputDecoration(t, hint: '0'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Label(loc.filterPriceMax),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _max,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: _inputDecoration(t, hint: '∞'),
                    ),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 16),

            // Days
            _Label(loc.filterDays),
            const SizedBox(height: 6),
            TextField(
              controller: _days,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: _inputDecoration(t, hint: loc.filterDays),
            ),
            const SizedBox(height: 16),

            // Category chips
            if (widget.categories.isNotEmpty) ...[
              _Label(loc.filterCategory),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: widget.categories.map((c) {
                  final selected = _category?.id == c.id;
                  return FilterChip(
                    label: Text(c.name),
                    selected: selected,
                    onSelected: (_) =>
                        setState(() => _category = selected ? null : c),
                    selectedColor: t.primary.withValues(alpha: 0.15),
                    checkmarkColor: t.primary,
                    labelStyle: AppTheme.text(
                      size: 13,
                      weight: selected ? 700 : 500,
                      color: selected ? t.primary : t.textPrimary,
                    ),
                    side: BorderSide(color: selected ? t.primary : t.border),
                    backgroundColor: t.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
            ],

            // Sort
            _Label(loc.filterSort),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _sortChip(t, loc.filterSortNewest, null),
                _sortChip(t, loc.filterSortPriceHigh, FeedFilters.orderPriceHigh),
                _sortChip(t, loc.filterSortPriceLow, FeedFilters.orderPriceLow),
              ],
            ),
            const SizedBox(height: 24),

            // Actions
            Row(children: [
              Expanded(
                child: AppButton.secondary(
                  label: loc.filterReset,
                  icon: Icons.refresh,
                  onPressed: widget.onReset,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton.primary(
                  label: loc.filterApply,
                  icon: Icons.check,
                  onPressed: _apply,
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _sortChip(AppTokens t, String label, String? value) {
    final selected = _ordering == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _ordering = value),
      selectedColor: t.primary.withValues(alpha: 0.15),
      labelStyle: AppTheme.text(
        size: 13,
        weight: selected ? 700 : 500,
        color: selected ? t.primary : t.textPrimary,
      ),
      side: BorderSide(color: selected ? t.primary : t.border),
      backgroundColor: t.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
    );
  }

  InputDecoration _inputDecoration(AppTokens t, {required String hint}) {
    return InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: t.surface,
      hintStyle: AppTheme.text(size: 14, weight: 500, color: t.textMuted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: t.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: t.primary),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return Text(text,
        style: AppTheme.text(size: 13, weight: 600, color: t.textSecondary));
  }
}
