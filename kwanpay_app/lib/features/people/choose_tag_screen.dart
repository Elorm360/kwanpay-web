import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/people_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/destination.dart';
import '../../core/utils/money_error.dart';
import '../../core/widgets/primary_button.dart';
import 'big_field.dart';

/// Pick, or change, the tag people use to pay you.
class ChooseTagScreen extends ConsumerStatefulWidget {
  final String? current;

  const ChooseTagScreen({super.key, this.current});

  @override
  ConsumerState<ChooseTagScreen> createState() => _ChooseTagScreenState();
}

class _ChooseTagScreenState extends ConsumerState<ChooseTagScreen> {
  late final _tag = TextEditingController(text: widget.current ?? '');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _tag.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final tag = cleanTag(_tag.text);
    if (tag == null) {
      setState(() => _error = 'Use 3 to 20 letters, numbers or underscores, starting with a letter.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(peopleServiceProvider).setTag(tag);
      ref.invalidate(myTagProvider);
      if (mounted) Navigator.pop(context, tag);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = moneyErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.paper,
    appBar: AppBar(title: const Text('Your KwanPay tag')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            'Friends use your tag to pay you, like @lily28. They also see your name.',
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.lg),
          BigField(
            label: 'Tag',
            controller: _tag,
            prefix: '@',
            autofocus: true,
            error: _error,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(text: _saving ? 'Saving…' : 'Save tag', onPressed: _save),
          const SizedBox(height: AppSpacing.md),
          Text(
            'You can change it once every 30 days. Nobody else can ever use a tag you give up.',
            style: AppTextStyles.caption,
          ),
        ],
      ),
    ),
  );
}
