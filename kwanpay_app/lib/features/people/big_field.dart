import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';

/// A large text field on an amber line, for the one or two things a money
/// screen asks for.
class BigField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? prefix;
  final String? suffix;
  final String? help;
  final String? error;
  final bool autofocus;
  final bool small;
  final int? maxLength;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const BigField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.prefix,
    this.suffix,
    this.help,
    this.error,
    this.autofocus = false,
    this.small = false,
    this.maxLength,
    this.keyboardType,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.title.copyWith(fontSize: small ? 18 : 25, fontWeight: FontWeight.w600);
    UnderlineInputBorder line(Color color, double width) =>
        UnderlineInputBorder(borderSide: BorderSide(color: color, width: width));
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: keyboardType,
      maxLength: maxLength,
      autocorrect: false,
      style: style,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: style.copyWith(color: AppColors.textSecondary.withValues(alpha: 0.5)),
        prefixText: prefix,
        prefixStyle: style,
        suffixText: suffix,
        helperText: help,
        helperMaxLines: 3,
        helperStyle: AppTextStyles.caption,
        errorText: error,
        errorMaxLines: 4,
        errorStyle: AppTextStyles.caption.copyWith(color: AppColors.error),
        counterText: '',
        filled: false,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        enabledBorder: line(AppColors.accent, 2),
        focusedBorder: line(AppColors.accent, 3),
        errorBorder: line(AppColors.error, 2),
        focusedErrorBorder: line(AppColors.error, 3),
      ),
    );
  }
}
