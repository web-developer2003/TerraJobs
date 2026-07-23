import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_exception.dart';
import '../l10n/gen/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../ui/app_theme.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/app_button.dart';
import '../ui/components/app_text_field.dart';
import '../ui/tokens.dart';

/// Entered right after registration: confirm the 6-digit code emailed to the
/// user. Success activates the account, stores tokens, and the app root swaps
/// to the authenticated tree (we pop back to it).
class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({
    super.key,
    required this.phone,
    required this.email,
  });

  final String phone;
  final String email;

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  static const int _cooldown = 60;

  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _busy = false;
  String? _codeServerError;
  int _secondsLeft = _cooldown;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCooldown(); // a code was just sent by the register call
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _secondsLeft = _cooldown);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_secondsLeft <= 1) {
        t.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  Future<void> _verify() async {
    setState(() => _codeServerError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().verifyEmail(
            phone: widget.phone,
            code: _code.text.trim(),
          );
      // Account is active + tokens stored -> the root now shows Home. Clear the
      // pushed register/verify screens.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on NetworkException catch (_) {
      if (!mounted) return;
      AppBanners.show(title: AppLocalizations.of(context).registerNetworkError);
    } on ApiTimeoutException catch (_) {
      if (!mounted) return;
      AppBanners.show(title: AppLocalizations.of(context).registerTimeoutError);
    } on ApiException catch (e) {
      // Bad/expired code (400) and cooldown (429) arrive here as the server's
      // `detail` message.
      if (!mounted) return;
      setState(() {
        _codeServerError = AppLocalizations.of(context).verifyErrorInvalid;
      });
      _formKey.currentState?.validate();
      AppBanners.show(title: e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _busy = true;
      _codeServerError = null;
    });
    try {
      await context.read<AuthProvider>().resendCode(widget.phone);
      _startCooldown();
    } on ApiException catch (e) {
      if (mounted) AppBanners.show(title: e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final tokens = AppTokens.of(context);
    final canResend = _secondsLeft == 0;

    return Scaffold(
      appBar: AppBar(title: Text(t.verifyTitle)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              Text(
                t.verifySubtitle(widget.email),
                style: AppTheme.text(
                    size: 14, weight: 500, color: tokens.textSecondary),
              ),
              const SizedBox(height: 24),
              Form(
                key: _formKey,
                child: AppTextField(
                  controller: _code,
                  label: t.verifyCodeLabel,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  validator: (v) {
                    if (_codeServerError != null) return _codeServerError;
                    if ((v ?? '').trim().length != 6) {
                      return t.verifyErrorInvalid;
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(height: 24),
              AppButton.primary(
                label: t.verifyButton,
                onPressed: _busy ? null : _verify,
                loading: _busy,
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: (_busy || !canResend) ? null : _resend,
                  child: Text(
                    canResend ? t.verifyResend : t.verifyResendIn(_secondsLeft),
                    style: AppTheme.text(
                      size: 13,
                      weight: 600,
                      color: canResend ? tokens.primary : tokens.textMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
