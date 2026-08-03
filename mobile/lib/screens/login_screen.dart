import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_exception.dart';
import '../core/format.dart';
import '../l10n/gen/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../ui/app_theme.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/app_button.dart';
import '../ui/components/app_text_field.dart';
import '../ui/motion.dart';
import '../ui/tokens.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  // Per-field server errors (ValidationException.fieldErrors).
  String? _phoneServerError;
  String? _passwordServerError;

  // Entrance animation
  late final AnimationController _entranceCtrl = AnimationController(
    vsync: this,
    duration: AppMotion.slow,
  );
  late final Animation<double> _opacity =
      Tween<double>(begin: 0.0, end: 1.0).animate(
    CurvedAnimation(parent: _entranceCtrl, curve: AppMotion.curve),
  );
  late final Animation<Offset> _slide =
      Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(
    CurvedAnimation(parent: _entranceCtrl, curve: AppMotion.curve),
  );

  @override
  void initState() {
    super.initState();
    // Let the page-transition frame settle, then start the entrance animation.
    // addPostFrameCallback avoids creating a raw Timer (which fake_async
    // would flag as pending at widget disposal in tests).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _entranceCtrl.forward();
    });
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  // Strips the mask and counts subscriber digits (everything after +998).
  static int _subscriberDigitCount(String maskedPhone) {
    final raw = maskedPhone.replaceAll(RegExp(r'\D'), '');
    // raw starts with 998 from the formatter prefix
    if (raw.startsWith('998')) return raw.length - 3;
    return raw.length;
  }

  Future<void> _submit() async {
    // Clear previous server errors before re-validating.
    setState(() {
      _phoneServerError = null;
      _passwordServerError = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _busy = true);
    try {
      await context
          .read<AuthProvider>()
          .login(e164FromMasked(_phone.text.trim()), _password.text);
      // AuthProvider notifies listeners; root Consumer navigates automatically.
    } on ValidationException catch (e) {
      // Show per-field errors inline; re-run form validation to paint them.
      setState(() {
        _phoneServerError =
            e.fieldErrors['phone']?.join(' ') ??
            e.fieldErrors['non_field_errors']?.join(' ');
        _passwordServerError = e.fieldErrors['password']?.join(' ');
      });
      _formKey.currentState?.validate();
    } on NetworkException catch (_) {
      if (!mounted) return;
      final t = AppLocalizations.of(context);
      AppBanners.show(title: t.loginNetworkError);
    } on ApiTimeoutException catch (_) {
      if (!mounted) return;
      final t = AppLocalizations.of(context);
      AppBanners.show(title: t.loginTimeoutError);
    } on ApiException catch (e) {
      if (!mounted) return;
      AppBanners.show(title: e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Password reset needs SMS verification, which is not wired yet. This
  /// dialog states that plainly — it never claims a reset was sent and never
  /// touches the network.
  void _showForgotPassword(BuildContext context, AppLocalizations t) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(20))),
        title: Text(t.forgotPassword),
        content: Text(t.forgotPasswordSmsSoon),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t.commonOk),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final tokens = AppTokens.of(context);

    return Scaffold(
      body: SafeArea(
        child: FadeTransition(
          opacity: _opacity,
          child: SlideTransition(
            position: _slide,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 40),
                    // ── Logo mark hero ──────────────────────────────────────
                    Center(
                      child: Image.asset(
                        'assets/brand/logo_mark.png',
                        width: 72,
                        height: 72,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      t.loginTitle,
                      textAlign: TextAlign.center,
                      style: AppTheme.text(
                          size: 28,
                          weight: 800,
                          color: tokens.textPrimary,
                          height: 1.15),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t.loginSubtitle,
                      textAlign: TextAlign.center,
                      style: AppTheme.text(
                          size: 15,
                          weight: 500,
                          color: tokens.textSecondary),
                    ),
                    const SizedBox(height: 36),
                    // ── Form ────────────────────────────────────────────────
                    Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppTextField(
                            controller: _phone,
                            label: t.loginPhoneLabel,
                            hint: t.loginPhoneHint,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [UzPhoneInputFormatter()],
                            validator: (v) {
                              if (_phoneServerError != null) {
                                return _phoneServerError;
                              }
                              if (v == null || v.trim().isEmpty) {
                                return t.loginPhoneValidatorEmpty;
                              }
                              if (_subscriberDigitCount(v) < 9) {
                                return t.loginPhoneValidatorShort;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          AppTextField(
                            controller: _password,
                            label: t.loginPasswordLabel,
                            obscure: true,
                            validator: (v) {
                              if (_passwordServerError != null) {
                                return _passwordServerError;
                              }
                              if (v == null || v.isEmpty) {
                                return t.loginPasswordValidatorEmpty;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 28),
                          AppButton.primary(
                            label: t.loginButton,
                            onPressed: _busy ? null : _submit,
                            loading: _busy,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Honestly gated: there is no reset flow until an SMS
                    // provider is wired (plan contract #7). No OTP is sent,
                    // no request is made — the dialog says exactly that.
                    TextButton(
                      onPressed: () => _showForgotPassword(context, t),
                      child: Text(
                        t.forgotPassword,
                        style: AppTheme.text(
                            size: 14,
                            weight: 500,
                            color: tokens.textSecondary),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const RegisterScreen())),
                      child: Text(
                        t.loginNoAccount,
                        style: AppTheme.text(
                            size: 14,
                            weight: 500,
                            color: tokens.primary),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
