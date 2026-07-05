import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';

/// Themed text field. All user-visible strings ([label], [hint], validator
/// messages) are passed in by the caller — no hard-coded copy here.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    this.controller,
    required this.label,
    this.hint,
    this.validator,
    this.keyboardType,
    this.obscure = false,
    this.prefix,
    this.inputFormatters,
  });

  final TextEditingController? controller;
  final String label;
  final String? hint;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final bool obscure;
  final Widget? prefix;
  final List<TextInputFormatter>? inputFormatters;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _obscured = widget.obscure;

  @override
  void didUpdateWidget(AppTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A changed `obscure` prop must win over any stale eye-toggle state.
    if (oldWidget.obscure != widget.obscure) _obscured = widget.obscure;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return TextFormField(
      controller: widget.controller,
      validator: widget.validator,
      keyboardType: widget.keyboardType,
      obscureText: _obscured,
      inputFormatters: widget.inputFormatters,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        prefixIcon: widget.prefix,
        suffixIcon: widget.obscure
            ? IconButton(
                icon: Icon(
                  _obscured
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: t.textSecondary,
                ),
                onPressed: () => setState(() => _obscured = !_obscured),
              )
            : null,
      ),
    );
  }
}

/// Formats raw digit input into an Uzbek phone mask: `+998 90 123 45 67`.
///
/// The rendered `+998 ` prefix is treated as chrome, not data. A pasted
/// number may carry the country code (stripped when the digit count
/// overflows 9). Known limitation: the cursor always snaps to the end
/// (mid-string edits reformat right-aligned).
class UzPhoneInputFormatter extends TextInputFormatter {
  static const _groups = [2, 3, 2, 2];

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var text = newValue.text;
    // Drop the rendered prefix so its digits are never mistaken for input.
    if (text.startsWith('+998')) text = text.substring(4);

    var digits = text.replaceAll(RegExp(r'\D'), '');
    // Pasted full numbers carry the country code; typed input can never
    // legitimately exceed 9 subscriber digits, so strip 998 on overflow.
    if (digits.length > 9 && digits.startsWith('998')) {
      digits = digits.substring(3);
    }
    if (digits.length > 9) digits = digits.substring(0, 9);
    if (digits.isEmpty) return const TextEditingValue(text: '');

    final buf = StringBuffer('+998');
    var i = 0;
    for (final g in _groups) {
      if (i >= digits.length) break;
      final end = (i + g < digits.length) ? i + g : digits.length;
      buf.write(' ');
      buf.write(digits.substring(i, end));
      i = end;
    }
    final formatted = buf.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
