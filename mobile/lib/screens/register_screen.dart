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
import '../ui/components/glass_card.dart';
import '../ui/tokens.dart';
import 'email_verification_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String _role = 'worker';
  bool _busy = false;

  // Per-field server errors
  String? _nameServerError;
  String? _emailServerError;
  String? _phoneServerError;
  String? _passwordServerError;

  static int _subscriberDigitCount(String maskedPhone) {
    final raw = maskedPhone.replaceAll(RegExp(r'\D'), '');
    if (raw.startsWith('998')) return raw.length - 3;
    return raw.length;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _nameServerError = null;
      _emailServerError = null;
      _phoneServerError = null;
      _passwordServerError = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final phone = e164FromMasked(_phone.text.trim());
    final email = _email.text.trim();
    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().register(
            phone: phone,
            email: email,
            password: _password.text,
            role: _role,
            firstName: _name.text.trim(),
          );
      if (mounted) {
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => EmailVerificationScreen(phone: phone, email: email),
        ));
      }
    } on ValidationException catch (e) {
      setState(() {
        _nameServerError = e.fieldErrors['first_name']?.join(' ');
        _emailServerError = e.fieldErrors['email']?.join(' ');
        _phoneServerError = e.fieldErrors['phone']?.join(' ') ??
            e.fieldErrors['non_field_errors']?.join(' ');
        _passwordServerError = e.fieldErrors['password']?.join(' ');
      });
      _formKey.currentState?.validate();
    } on NetworkException catch (_) {
      if (!mounted) return;
      final t = AppLocalizations.of(context);
      AppBanners.show(title: t.registerNetworkError);
    } on ApiTimeoutException catch (_) {
      if (!mounted) return;
      final t = AppLocalizations.of(context);
      AppBanners.show(title: t.registerTimeoutError);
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

    return Scaffold(
      appBar: AppBar(
        title: Text(t.registerTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Text(
                t.registerSubtitle,
                style: AppTheme.text(
                    size: 14, weight: 500, color: tokens.textSecondary),
              ),
              const SizedBox(height: 20),

              // ── Role picker: two GlassCard tiles ─────────────────────────
              Row(
                children: [
                  Expanded(
                    child: _RoleTile(
                      label: t.registerRoleWorkerLabel,
                      description: t.registerRoleWorkerDesc,
                      icon: Icons.construction_rounded,
                      selected: _role == 'worker',
                      onTap: () => setState(() => _role = 'worker'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _RoleTile(
                      label: t.registerRoleHirerLabel,
                      description: t.registerRoleHirerDesc,
                      icon: Icons.person_search_rounded,
                      selected: _role == 'hirer',
                      onTap: () => setState(() => _role = 'hirer'),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // ── Form ────────────────────────────────────────────────────
              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppTextField(
                      controller: _name,
                      label: t.registerNameLabel,
                      validator: (v) {
                        if (_nameServerError != null) return _nameServerError;
                        if (v == null || v.trim().isEmpty) {
                          return t.registerNameValidatorEmpty;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _email,
                      label: t.registerEmailLabel,
                      keyboardType: TextInputType.emailAddress,
                      validator: (v) {
                        if (_emailServerError != null) return _emailServerError;
                        final val = (v ?? '').trim();
                        if (val.isEmpty) {
                          return t.registerEmailValidatorEmpty;
                        }
                        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch(val)) {
                          return t.registerEmailValidatorInvalid;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _phone,
                      label: t.registerPhoneLabel,
                      hint: t.registerPhoneHint,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [UzPhoneInputFormatter()],
                      validator: (v) {
                        if (_phoneServerError != null) return _phoneServerError;
                        if (v == null || v.trim().isEmpty) {
                          return t.registerPhoneValidatorEmpty;
                        }
                        if (_subscriberDigitCount(v) < 9) {
                          return t.registerPhoneValidatorShort;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _password,
                      label: t.registerPasswordLabel,
                      obscure: true,
                      validator: (v) {
                        if (_passwordServerError != null) {
                          return _passwordServerError;
                        }
                        if (v == null || v.isEmpty) {
                          return t.registerPasswordValidatorEmpty;
                        }
                        if (v.length < 6) {
                          return t.registerPasswordValidatorShort;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _confirm,
                      label: t.registerConfirmPasswordLabel,
                      obscure: true,
                      validator: (v) {
                        if (v == null || v.isEmpty) {
                          return t.registerConfirmPasswordValidatorEmpty;
                        }
                        if (v != _password.text) {
                          return t.registerConfirmPasswordValidatorMismatch;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 28),
                    AppButton.primary(
                      label: t.registerButton,
                      onPressed: _busy ? null : _submit,
                      loading: _busy,
                    ),
                  ],
                ),
              ),

              if (_role == 'worker') ...[
                const SizedBox(height: 16),
                Text(
                  t.registerWorkerNote,
                  style: AppTheme.text(
                      size: 12, weight: 500, color: tokens.textMuted),
                ),
              ],
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleTile extends StatelessWidget {
  const _RoleTile({
    required this.label,
    required this.description,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String description;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 28,
            color: selected ? tokens.primary : tokens.textMuted,
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: AppTheme.text(
              size: 14,
              weight: 700,
              color: selected ? tokens.primary : tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            description,
            style: AppTheme.text(
                size: 12, weight: 500, color: tokens.textSecondary),
            maxLines: 2,
          ),
          const SizedBox(height: 8),
          // Selection indicator
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 3,
            decoration: BoxDecoration(
              color: selected ? tokens.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}
