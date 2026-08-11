// mobile/lib/screens/profile_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/api_exception.dart';
import '../core/format.dart';
import '../l10n/gen/app_localizations.dart';
import '../models/user.dart';
import '../providers/auth_provider.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/app_button.dart';
import '../ui/components/app_text_field.dart';
import '../ui/components/confirm_dialog.dart';
import '../ui/components/glass_card.dart';
import '../ui/tokens.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final auth = context.watch<AuthProvider>();
    final user = auth.user!;
    final w = user.workerProfile;
    final tok = AppTokens.of(context);
    final theme = Theme.of(context);
    final displayName = user.fullName.isNotEmpty ? user.fullName : user.phone;

    return Scaffold(
      appBar: AppBar(
        title: Text(t.profileTitle),
        actions: [
          IconButton(
            tooltip: t.profileSettings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const SettingsScreen(),
            )),
          ),
        ],
      ),
      body: Column(
        children: [
          // Glass header — pinned above the scroll (not a ListView child),
          // matching WalletScreen's hero pattern: GlassCard(blur: true) is
          // only within the static-surface perf budget (spec §2.5) if it
          // never scrolls.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: GlassCard(
              blur: true,
              padding: const EdgeInsets.all(24),
              // A bare Column hugs its widest child, which left the card
              // narrower than every row beneath it. The infinite-width sizer
              // pins the card to the full row width; the Column keeps its
              // default centre alignment so the contents stay centred.
              child: Column(
                children: [
                  const SizedBox(width: double.infinity),
                  const _ProfileAvatar(radius: 40),
                  const SizedBox(height: 12),
                  Text(
                    displayName,
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(user.phone,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: tok.textSecondary)),
                  const SizedBox(height: 10),
                  // Role badge
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    decoration: BoxDecoration(
                      color: tok.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                          color: tok.primary.withValues(alpha: 0.25)),
                    ),
                    child: Text(
                      user.isWorker ? t.profileWorker : t.profileHirer,
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: tok.primary),
                    ),
                  ),
                  // MyID verified badge
                  if (w != null && w.isMyidVerified) ...[
                    const SizedBox(height: 8),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.verified_rounded,
                          size: 16, color: tok.success),
                      const SizedBox(width: 4),
                      Text(t.profileVerifiedBadge,
                          style: theme.textTheme.labelMedium
                              ?.copyWith(color: tok.success)),
                    ]),
                  ],
                ],
              ),
            ),
          ),

          // The header above is pinned, so rows used to cut off hard against
          // its bottom edge mid-scroll. Fading the first few pixels lets them
          // dissolve under the card instead.
          Expanded(
            child: ShaderMask(
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black],
                stops: [0.0, 0.035],
              ).createShader(bounds),
              blendMode: BlendMode.dstIn,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  // ── Edit name (both roles) ────────────────────────────────
                  _ProfileTile(
                    icon: Icons.badge_outlined,
                    title: t.profileEditName,
                    trailingIcon: Icons.edit_outlined,
                    onTap: () => _showEditName(context, user, t),
                  ),
                  const SizedBox(height: 8),

                  // ── Change phone number (Phase F #7) ──────────────────────
                  _ProfileTile(
                    icon: Icons.phone_iphone_outlined,
                    title: t.profileChangePhone,
                    subtitle: user.phone,
                    trailingIcon: Icons.chevron_right_rounded,
                    onTap: () => showDialog(
                      context: context,
                      builder: (_) => ChangePhoneDialog(t: t),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // ── Change password (Phase F #7) ──────────────────────────
                  _ProfileTile(
                    icon: Icons.lock_outline,
                    title: t.profileChangePassword,
                    trailingIcon: Icons.chevron_right_rounded,
                    onTap: () => showDialog(
                      context: context,
                      builder: (_) => ChangePasswordDialog(t: t),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // ── Worker stats ──────────────────────────────────────────
                  if (w != null) ...[
                    _ProfileTile(
                      icon: Icons.payments_outlined,
                      title: t.profileDailyRate,
                      trailing: formatSom(w.dailyRate, lang),
                      trailingIcon: Icons.edit_outlined,
                      onTap: () => _showEditRate(context, w.dailyRate, t, lang),
                    ),
                    const SizedBox(height: 8),
                    _ProfileTile(
                      icon: Icons.star_rounded,
                      iconColor: tok.warning,
                      title: t.profileRating,
                      trailing:
                          '${w.ratingAvg.toStringAsFixed(1)} · ${w.jobsCompleted} ${t.profileJobsCompleted}',
                    ),
                    const SizedBox(height: 8),
                  ],

                  // ── Settings shortcut ─────────────────────────────────────
                  _ProfileTile(
                    icon: Icons.settings_outlined,
                    title: t.profileSettings,
                    subtitle: t.profileSettingsSubtitle,
                    trailingIcon: Icons.chevron_right_rounded,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const SettingsScreen(),
                    )),
                  ),

                  const SizedBox(height: 24),

                  // ── Log out ────────────────────────────────────────────────
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      foregroundColor: tok.danger,
                      side:
                          BorderSide(color: tok.danger.withValues(alpha: 0.4)),
                      shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(Radius.circular(14))),
                    ),
                    onPressed: () => _logOut(context, t),
                    icon: const Icon(Icons.logout_rounded),
                    label: Text(t.profileLogOut),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Logout: confirm first, then call the EXISTING choreography exactly —
  // AuthProvider.logout() runs beforeLogout teardown (push unregister,
  // realtime disconnect) before clearing tokens. Never reimplement any of
  // that here.
  Future<void> _logOut(BuildContext context, AppLocalizations t) async {
    final confirmed = await showConfirmDialog(
      context,
      title: t.profileLogOutConfirmTitle,
      body: t.profileLogOutConfirmBody,
      confirmLabel: t.profileLogOutConfirmAction,
      cancelLabel: t.profileLogOutConfirmCancel,
      destructive: true,
    );
    if (confirmed && context.mounted) {
      await context.read<AuthProvider>().logout();
    }
  }

  Future<void> _showEditRate(
    BuildContext context,
    double currentRate,
    AppLocalizations t,
    String lang,
  ) async {
    final controller =
        TextEditingController(text: currentRate.toStringAsFixed(0));
    await showDialog(
      context: context,
      builder: (ctx) =>
          _EditRateDialog(controller: controller, t: t, lang: lang),
    );
    controller.dispose();
  }

  Future<void> _showEditName(
    BuildContext context,
    AppUser user,
    AppLocalizations t,
  ) async {
    await showDialog(
      context: context,
      builder: (ctx) => _EditNameDialog(
        initialFirst: user.firstName,
        initialLast: user.lastName ?? '',
        t: t,
      ),
    );
  }
}

// Reusable profile row tile (translucent fill, no blur — perf budget §2.5).
class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.trailingIcon,
    this.iconColor,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? trailing;
  final IconData? trailingIcon;
  final Color? iconColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tok = AppTokens.of(context);
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: tok.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tok.border),
        ),
        child: Row(children: [
          Icon(icon, size: 20, color: iconColor ?? tok.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                if (subtitle != null)
                  Text(subtitle!,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: tok.textSecondary)),
              ],
            ),
          ),
          if (trailing != null)
            Text(trailing!,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: tok.textSecondary)),
          if (trailingIcon != null) ...[
            const SizedBox(width: 4),
            Icon(trailingIcon, size: 18, color: tok.textMuted),
          ],
        ]),
      ),
    );
  }
}

class _EditRateDialog extends StatefulWidget {
  const _EditRateDialog(
      {required this.controller, required this.t, required this.lang});
  final TextEditingController controller;
  final AppLocalizations t;
  final String lang;

  @override
  State<_EditRateDialog> createState() => _EditRateDialogState();
}

class _EditRateDialogState extends State<_EditRateDialog> {
  String _preview = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _update();
    widget.controller.addListener(_update);
  }

  void _update() {
    final v = double.tryParse(widget.controller.text);
    setState(() {
      _preview = v != null && v > 0
          ? widget.t.profileEditRatePreview(formatSom(v, widget.lang))
          : '';
    });
  }

  Future<void> _save() async {
    final v = double.tryParse(widget.controller.text);
    if (v == null || v <= 0) return;

    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().updateWorkerProfile({'daily_rate': v});
      if (mounted) Navigator.pop(context);
    } on NetworkException {
      if (mounted) AppBanners.show(title: widget.t.loginNetworkError);
    } on ApiTimeoutException {
      if (mounted) AppBanners.show(title: widget.t.loginTimeoutError);
    } on ApiException catch (e) {
      if (mounted) AppBanners.show(title: e.message);
    } catch (e) {
      if (mounted) AppBanners.show(title: e.toString());
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return AlertDialog(
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20))),
      title: Text(t.profileEditRateTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            controller: widget.controller,
            label: t.profileEditRateLabel,
            keyboardType: const TextInputType.numberWithOptions(decimal: false),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          if (_preview.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_preview,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppTokens.of(context).textSecondary)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(t.profileEditRateCancel),
        ),
        AppButton.primary(
          loading: _busy,
          onPressed: _busy ? null : _save,
          label: t.profileEditRateSave,
        ),
      ],
    );
  }
}

enum _AvatarAction { camera, gallery, remove }

/// Circular avatar for the current user: shows the network [avatarUrl] when
/// present (with an initials fallback on load error), overlaid with a camera
/// badge. Tapping opens a picker sheet (camera / gallery / remove) and drives
/// AuthProvider.uploadAvatar / removeAvatar, dimming with a spinner while busy.
class _ProfileAvatar extends StatefulWidget {
  const _ProfileAvatar({required this.radius});
  final double radius;

  @override
  State<_ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<_ProfileAvatar> {
  final ImagePicker _picker = ImagePicker();
  bool _busy = false;

  /// The avatar URL that failed to load — compared against the current URL so
  /// a freshly-uploaded photo is retried rather than staying on the fallback.
  String? _erroredUrl;

  @override
  Widget build(BuildContext context) {
    final tok = AppTokens.of(context);
    final theme = Theme.of(context);
    final user = context.watch<AuthProvider>().user!;
    final url = user.avatarUrl;
    final showImage = url != null && url != _erroredUrl;
    final initials = user.firstName.isNotEmpty
        ? user.firstName[0].toUpperCase()
        : user.phone.isNotEmpty
            ? user.phone[0]
            : '?';

    return GestureDetector(
      onTap: _busy ? null : () => _openSheet(hasPhoto: url != null),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            radius: widget.radius,
            backgroundColor: tok.primary.withValues(alpha: 0.15),
            backgroundImage: showImage ? NetworkImage(url) : null,
            onBackgroundImageError: showImage
                ? (_, __) {
                    if (mounted) setState(() => _erroredUrl = url);
                  }
                : null,
            child: showImage
                ? null
                : Text(initials,
                    style: theme.textTheme.displaySmall
                        ?.copyWith(color: tok.primary)),
          ),
          if (_busy)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.35),
                ),
                child: const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  ),
                ),
              ),
            ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: tok.primary,
                shape: BoxShape.circle,
                border: Border.all(color: tok.surface, width: 2),
              ),
              child: const Icon(Icons.camera_alt_rounded,
                  size: 16, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openSheet({required bool hasPhoto}) async {
    final t = AppLocalizations.of(context);
    final tok = AppTokens.of(context);
    final action = await showModalBottomSheet<_AvatarAction>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(t.profileTakePhoto),
              onTap: () => Navigator.pop(ctx, _AvatarAction.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(t.profileChooseFromGallery),
              onTap: () => Navigator.pop(ctx, _AvatarAction.gallery),
            ),
            if (hasPhoto)
              ListTile(
                leading: Icon(Icons.delete_outline, color: tok.danger),
                title: Text(t.profileRemovePhoto,
                    style: TextStyle(color: tok.danger)),
                onTap: () => Navigator.pop(ctx, _AvatarAction.remove),
              ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == _AvatarAction.remove) {
      await _remove();
    } else {
      await _pickAndUpload(action == _AvatarAction.camera
          ? ImageSource.camera
          : ImageSource.gallery);
    }
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    final t = AppLocalizations.of(context);
    final auth = context.read<AuthProvider>();
    XFile? shot;
    try {
      shot = await _picker.pickImage(
          source: source, maxWidth: 1080, imageQuality: 85);
    } catch (e) {
      if (mounted) AppBanners.show(title: e.toString());
      return;
    }
    if (shot == null || !mounted) return; // user cancelled the picker
    setState(() => _busy = true);
    try {
      await auth.uploadAvatar(shot);
    } on NetworkException {
      if (mounted) AppBanners.show(title: t.loginNetworkError);
    } on ApiTimeoutException {
      if (mounted) AppBanners.show(title: t.loginTimeoutError);
    } on ApiException catch (e) {
      if (mounted) AppBanners.show(title: e.message);
    } catch (e) {
      if (mounted) AppBanners.show(title: e.toString());
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _remove() async {
    final t = AppLocalizations.of(context);
    final auth = context.read<AuthProvider>();
    setState(() => _busy = true);
    try {
      await auth.removeAvatar();
    } on NetworkException {
      if (mounted) AppBanners.show(title: t.loginNetworkError);
    } on ApiTimeoutException {
      if (mounted) AppBanners.show(title: t.loginTimeoutError);
    } on ApiException catch (e) {
      if (mounted) AppBanners.show(title: e.message);
    } catch (e) {
      if (mounted) AppBanners.show(title: e.toString());
    }
    if (mounted) setState(() => _busy = false);
  }
}

/// Minimum length enforced client-side before the request is sent. Django's
/// default MinimumLengthValidator uses the same 8.
const int kMinPasswordLength = 8;

/// In-session password change (contract #6). Client-side checks: new ==
/// confirm and a minimum length; the backend owns the real strength rules and
/// the current-password check, whose 400s are mapped to localized copy here.
class ChangePasswordDialog extends StatefulWidget {
  const ChangePasswordDialog({super.key, required this.t});
  final AppLocalizations t;

  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = widget.t;
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _busy = true);
    String failure;
    try {
      await context.read<AuthProvider>().changePassword(
            currentPassword: _current.text,
            newPassword: _next.text,
          );
      if (mounted) Navigator.pop(context);
      AppBanners.show(title: t.passwordChanged);
      return;
    } on ValidationException catch (e) {
      failure = e.fieldErrors.containsKey('new_password')
          ? t.passwordTooWeak
          : e.fieldErrors.containsKey('current_password')
              ? t.passwordWrongCurrent
              : e.message;
    } on ApiRequestException catch (e) {
      // The view returns {"detail": "Current password is incorrect."} as a
      // plain 400 — the only non-field 400 this endpoint can produce.
      failure = e.statusCode == 400 ? t.passwordWrongCurrent : e.message;
    } on NetworkException {
      failure = t.loginNetworkError;
    } on ApiTimeoutException {
      failure = t.loginTimeoutError;
    } on ApiException catch (e) {
      failure = e.message;
    }
    if (mounted) {
      setState(() {
        _error = failure;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final tok = AppTokens.of(context);
    return AlertDialog(
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20))),
      title: Text(t.profileChangePassword),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppTextField(
              controller: _current,
              label: t.currentPassword,
              obscure: true,
              validator: (v) => (v == null || v.isEmpty)
                  ? t.loginPasswordValidatorEmpty
                  : null,
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _next,
              label: t.newPassword,
              obscure: true,
              validator: (v) {
                if (v == null || v.isEmpty) {
                  return t.loginPasswordValidatorEmpty;
                }
                if (v.length < kMinPasswordLength) return t.passwordTooShort;
                return null;
              },
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _confirm,
              label: t.confirmPassword,
              obscure: true,
              validator: (v) => v == _next.text ? null : t.passwordMismatch,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: tok.danger)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        AppButton.primary(
          loading: _busy,
          onPressed: _busy ? null : _save,
          label: t.commonSave,
        ),
      ],
    );
  }
}

/// Phone-number change (contract #7). PATCHes `/me/ {phone}`; the number is
/// unique server-side, so a collision comes back as [PhoneInUseException] and
/// is shown inline. There is no OTP step — phone verification is SMS-gated.
class ChangePhoneDialog extends StatefulWidget {
  const ChangePhoneDialog({super.key, required this.t});
  final AppLocalizations t;

  @override
  State<ChangePhoneDialog> createState() => _ChangePhoneDialogState();
}

class _ChangePhoneDialogState extends State<ChangePhoneDialog> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  // Digits after the +998 prefix rendered by UzPhoneInputFormatter.
  static int _subscriberDigits(String masked) {
    final raw = masked.replaceAll(RegExp(r'\D'), '');
    return raw.startsWith('998') ? raw.length - 3 : raw.length;
  }

  Future<void> _save() async {
    final t = widget.t;
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _busy = true);
    String failure;
    try {
      await context
          .read<AuthProvider>()
          .updatePhone(phone: e164FromMasked(_phone.text.trim()));
      if (mounted) Navigator.pop(context);
      AppBanners.show(title: t.phoneChanged);
      return;
    } on PhoneInUseException {
      failure = t.phoneInUse;
    } on NetworkException {
      failure = t.loginNetworkError;
    } on ApiTimeoutException {
      failure = t.loginTimeoutError;
    } on ApiException catch (e) {
      failure = e.message;
    }
    if (mounted) {
      setState(() {
        _error = failure;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final tok = AppTokens.of(context);
    return AlertDialog(
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20))),
      title: Text(t.profileChangePhone),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppTextField(
              controller: _phone,
              label: t.newPhone,
              hint: t.loginPhoneHint,
              keyboardType: TextInputType.phone,
              inputFormatters: [UzPhoneInputFormatter()],
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return t.loginPhoneValidatorEmpty;
                }
                if (_subscriberDigits(v) < 9) return t.phoneInvalid;
                return null;
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: tok.danger)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        AppButton.primary(
          loading: _busy,
          onPressed: _busy ? null : _save,
          label: t.commonSave,
        ),
      ],
    );
  }
}

class _EditNameDialog extends StatefulWidget {
  const _EditNameDialog({
    required this.initialFirst,
    required this.initialLast,
    required this.t,
  });
  final String initialFirst;
  final String initialLast;
  final AppLocalizations t;

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late final TextEditingController _first =
      TextEditingController(text: widget.initialFirst);
  late final TextEditingController _last =
      TextEditingController(text: widget.initialLast);
  bool _busy = false;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = widget.t;
    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().updateMe(
            firstName: _first.text.trim(),
            lastName: _last.text.trim(),
          );
      if (mounted) Navigator.pop(context);
    } on NetworkException {
      if (mounted) AppBanners.show(title: t.loginNetworkError);
    } on ApiTimeoutException {
      if (mounted) AppBanners.show(title: t.loginTimeoutError);
    } on ApiException catch (e) {
      if (mounted) AppBanners.show(title: e.message);
    } catch (e) {
      if (mounted) AppBanners.show(title: e.toString());
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return AlertDialog(
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20))),
      title: Text(t.profileEditName),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextField(controller: _first, label: t.profileFirstName),
          const SizedBox(height: 12),
          AppTextField(controller: _last, label: t.profileLastName),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(t.profileEditNameCancel),
        ),
        AppButton.primary(
          loading: _busy,
          onPressed: _busy ? null : _save,
          label: t.profileEditNameSave,
        ),
      ],
    );
  }
}
