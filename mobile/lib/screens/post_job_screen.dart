import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_exception.dart';
import '../l10n/gen/app_localizations.dart';
import '../models/user.dart';
import '../providers/jobs_provider.dart';
import '../ui/app_theme.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/app_button.dart';
import '../ui/components/app_text_field.dart';
import '../ui/components/confirm_dialog.dart';
import '../ui/tokens.dart';

class PostJobScreen extends StatefulWidget {
  const PostJobScreen({super.key});

  /// Finder handles for the two steppers — both render the same +/- icons,
  /// so callers (and tests) must scope by key to reach one of them.
  static const Key daysStepperKey = Key('post-job-days-stepper');
  static const Key workersStepperKey = Key('post-job-workers-stepper');

  @override
  State<PostJobScreen> createState() => _PostJobScreenState();
}

class _PostJobScreenState extends State<PostJobScreen> {
  static const String _defaultCity = 'Tashkent';
  static const int _minDays = 1;
  static const int _maxDays = 30;
  static const int _minWorkers = 1;
  static const int _maxWorkers = 20;

  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _city = TextEditingController(text: _defaultCity);
  final _district = TextEditingController();
  final _address = TextEditingController();
  final _budget = TextEditingController();
  int _days = _minDays;
  int _workersNeeded = _minWorkers;
  Category? _category;
  bool _busy = false;

  // Per-field server errors (ValidationException.fieldErrors).
  String? _titleServerError;
  String? _categoryServerError;

  bool get _isDirty =>
      _title.text.isNotEmpty ||
      _desc.text.isNotEmpty ||
      _city.text.trim() != _defaultCity ||
      _district.text.isNotEmpty ||
      _address.text.isNotEmpty ||
      _budget.text.isNotEmpty ||
      _days != _minDays ||
      _workersNeeded != _minWorkers ||
      _category != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<JobsProvider>().loadCategories();
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _city.dispose();
    _district.dispose();
    _address.dispose();
    _budget.dispose();
    super.dispose();
  }

  /// Resolves true when it is OK to leave: the form is pristine, or the user
  /// confirmed discarding their changes.
  Future<bool> _confirmLeave() async {
    if (!_isDirty) return true;
    final t = AppLocalizations.of(context);
    return showConfirmDialog(
      context,
      title: t.postJobLeaveTitle,
      body: t.postJobLeaveBody,
      confirmLabel: t.postJobLeaveConfirm,
      cancelLabel: t.postJobLeaveCancel,
      destructive: true,
    );
  }

  Future<void> _submit() async {
    // Clear previous server errors before re-validating.
    setState(() {
      _titleServerError = null;
      _categoryServerError = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final budgetText = _budget.text.trim();
    final estimatedBudget =
        budgetText.isEmpty ? null : double.tryParse(budgetText);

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
            estimatedBudget: estimatedBudget,
            workersNeeded: _workersNeeded,
          );
      if (mounted) Navigator.of(context).pop();
    } on ValidationException catch (e) {
      // Show per-field errors inline; re-run form validation to paint them.
      setState(() {
        _titleServerError = e.fieldErrors['title']?.join(' ') ??
            e.fieldErrors['non_field_errors']?.join(' ');
        _categoryServerError = e.fieldErrors['category_id']?.join(' ') ??
            e.fieldErrors['category']?.join(' ');
      });
      _formKey.currentState?.validate();
    } on NetworkException catch (_) {
      if (!mounted) return;
      AppBanners.show(title: AppLocalizations.of(context).loginNetworkError);
    } on ApiTimeoutException catch (_) {
      if (!mounted) return;
      AppBanners.show(title: AppLocalizations.of(context).loginTimeoutError);
    } on ApiException catch (e) {
      if (!mounted) return;
      AppBanners.show(title: e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final tokens = AppTokens.of(context);
    final jobsProvider = context.watch<JobsProvider>();
    final cats = jobsProvider.categories;
    final catsLoading = jobsProvider.categoriesLoading;
    final catsError = jobsProvider.categoriesError;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final shouldLeave = await _confirmLeave();
        if (shouldLeave && mounted) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(t.postJobTitle)),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              // ── Title ──────────────────────────────────────────────────
              AppTextField(
                controller: _title,
                label: t.postJobTitleLabel,
                validator: (v) {
                  if (_titleServerError != null) return _titleServerError;
                  if (v == null || v.trim().isEmpty) {
                    return t.postJobTitleValidatorEmpty;
                  }
                  if (v.trim().length < 3) return t.postJobTitleValidatorShort;
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // ── Category picker (chips from live provider categories) ──
              // Issue 2: category is REQUIRED to submit, so a failed fetch
              // must offer a retry instead of leaving the picker permanently
              // empty (categories used to be treated as decorative).
              if (cats.isEmpty && catsLoading) ...[
                Text(t.postJobCategoryLabel,
                    style: AppTheme.text(
                        size: 13, weight: 600, color: tokens.textSecondary)),
                const SizedBox(height: 8),
                Row(children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Text(t.commonLoading,
                      style: AppTheme.text(
                          size: 13, weight: 500, color: tokens.textSecondary)),
                ]),
              ] else if (cats.isEmpty && catsError != null) ...[
                Text(t.postJobCategoryLabel,
                    style: AppTheme.text(
                        size: 13, weight: 600, color: tokens.textSecondary)),
                const SizedBox(height: 8),
                Text(catsError,
                    style: AppTheme.text(
                        size: 13, weight: 500, color: tokens.danger)),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => context.read<JobsProvider>().loadCategories(),
                  child: Text(t.commonRetry),
                ),
              ] else
                FormField<Category>(
                  validator: (_) {
                    if (_categoryServerError != null) return _categoryServerError;
                    if (_category == null) return t.postJobCategoryValidatorEmpty;
                    return null;
                  },
                  builder: (state) => _CategoryPicker(
                    categories: cats,
                    selected: _category,
                    label: t.postJobCategoryLabel,
                    errorText: state.errorText,
                    onSelected: (c) {
                      setState(() {
                        _category = c;
                        _categoryServerError = null;
                      });
                      // Repaint the field so a visible error clears at once.
                      state.validate();
                    },
                  ),
                ),
              const SizedBox(height: 14),

              // ── Description ────────────────────────────────────────────
              AppTextField(
                controller: _desc,
                label: t.postJobDescLabel,
                hint: t.postJobDescHint,
              ),
              const SizedBox(height: 14),

              // ── City + District ────────────────────────────────────────
              Row(children: [
                Expanded(
                  child: AppTextField(
                    controller: _city,
                    label: t.postJobCityLabel,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppTextField(
                    controller: _district,
                    label: t.postJobDistrictLabel,
                  ),
                ),
              ]),
              const SizedBox(height: 14),

              // ── Address ────────────────────────────────────────────────
              AppTextField(
                controller: _address,
                label: t.postJobAddressLabel,
                hint: t.postJobAddressHint,
              ),
              const SizedBox(height: 20),

              // ── Days stepper (1..30) ───────────────────────────────────
              _CountStepper(
                key: PostJobScreen.daysStepperKey,
                value: _days,
                min: _minDays,
                max: _maxDays,
                label: t.postJobDaysLabel,
                onChanged: (v) => setState(() => _days = v),
              ),
              const SizedBox(height: 12),

              // ── Headcount stepper (1..20) — multi-worker jobs ──────────
              _CountStepper(
                key: PostJobScreen.workersStepperKey,
                value: _workersNeeded,
                min: _minWorkers,
                max: _maxWorkers,
                label: t.postJobWorkersNeededLabel,
                onChanged: (v) => setState(() => _workersNeeded = v),
              ),
              const SizedBox(height: 20),

              // ── Estimated budget (optional, digits only) ───────────────
              AppTextField(
                controller: _budget,
                label: t.postJobBudgetLabel,
                hint: t.postJobBudgetHint,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (v) {
                  final s = v?.trim() ?? '';
                  if (s.isEmpty) return null; // optional — empty is fine
                  final n = double.tryParse(s);
                  if (n == null || n <= 0) {
                    return t.postJobBudgetValidatorInvalid;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 28),

              // ── Submit ─────────────────────────────────────────────────
              AppButton.primary(
                label: t.postJobButton,
                onPressed: _busy ? null : _submit,
                loading: _busy,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Category Picker ──────────────────────────────────────────────────────────

class _CategoryPicker extends StatelessWidget {
  const _CategoryPicker({
    required this.categories,
    required this.selected,
    required this.onSelected,
    required this.label,
    this.errorText,
  });

  final List<Category> categories;
  final Category? selected;
  final ValueChanged<Category> onSelected;
  final String label;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style:
              AppTheme.text(size: 13, weight: 600, color: tokens.textSecondary),
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: categories.map((c) {
              final isSelected = selected?.id == c.id;
              return FilterChip(
                label: Text(c.name),
                selected: isSelected,
                onSelected: (_) => onSelected(c),
                selectedColor: tokens.primary.withValues(alpha: 0.15),
                checkmarkColor: tokens.primary,
                labelStyle: AppTheme.text(
                  size: 13,
                  weight: isSelected ? 700 : 500,
                  color: isSelected ? tokens.primary : tokens.textPrimary,
                ),
                side: BorderSide(
                  color: isSelected ? tokens.primary : tokens.border,
                ),
                backgroundColor: tokens.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              );
            }).toList(),
          ),
        ],
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              errorText!,
              style:
                  AppTheme.text(size: 12, weight: 500, color: tokens.danger),
            ),
          ),
      ],
    );
  }
}

// ── Count Stepper (days / workers) ───────────────────────────────────────────

class _CountStepper extends StatelessWidget {
  const _CountStepper({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    required this.onChanged,
  });

  final int value;
  final int min;
  final int max;
  final String label;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Row(
      children: [
        Text(
          '$label:',
          style:
              AppTheme.text(size: 14, weight: 600, color: tokens.textSecondary),
        ),
        const SizedBox(width: 16),
        IconButton.filledTonal(
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            '$value',
            style:
                AppTheme.text(size: 20, weight: 700, color: tokens.textPrimary),
          ),
        ),
        IconButton.filledTonal(
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}
