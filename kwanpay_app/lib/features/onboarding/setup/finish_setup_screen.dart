import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/profile_model.dart';
import '../../../core/services/app_lock_service.dart';
import '../../../core/services/profile_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/theme_colors.dart';
import '../../../core/widgets/primary_button.dart';
import '../../business/data/business_provider.dart';
import '../../navigation/main_navigation_screen.dart';
import 'phone_rules.dart';

/// The steps right after the email code: what you use KwanPay for, where you live, your phone
/// number, and (where the phone supports it) fingerprint or face unlock.
/// Shown once; anyone missing a country or phone sees it at next sign-in.
class FinishSetupScreen extends StatefulWidget {
  final ProfileModel profile;

  const FinishSetupScreen({super.key, required this.profile});

  @override
  State<FinishSetupScreen> createState() => _FinishSetupScreenState();
}

enum _Step { use, country, phone, security, done }

class _FinishSetupScreenState extends State<FinishSetupScreen> {
  static const _favourites = ['GH', 'NG', 'KE', 'ZA', 'GB', 'US'];

  final _phoneController = TextEditingController();
  final _lock = AppLockService();

  _Step _step = _Step.use;
  AccountUse? _use;
  Country? _country;
  String? _phoneError;
  bool _saving = false;
  bool _lockAvailable = false;

  @override
  void initState() {
    super.initState();
    _country = _initialCountry();
    _phoneController.text = _nationalPart(widget.profile.phone);
    _lock.isAvailable().then((ok) {
      if (mounted) setState(() => _lockAvailable = ok);
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  // Saved country first, else the phone's region; the person confirms it.
  Country? _initialCountry() {
    final saved = widget.profile.country.trim();
    if (saved.isNotEmpty) {
      final found = Country.tryParse(saved);
      if (found != null) return found;
    }
    final region = WidgetsBinding.instance.platformDispatcher.locale.countryCode;
    return region == null ? null : Country.tryParse(region);
  }

  String _nationalPart(String phone) {
    final code = _country?.phoneCode;
    if (code != null && phone.startsWith('+$code')) {
      return phone.substring(code.length + 1);
    }
    return phone;
  }

  List<_Step> get _steps => [_Step.use, _Step.country, _Step.phone, if (_lockAvailable) _Step.security];

  String get _firstName {
    final name = widget.profile.fullName.trim();
    return name.isEmpty ? '' : name.split(RegExp(r'\s+')).first;
  }

  void _pickCountry({bool thenNext = false}) {
    showCountryPicker(
      context: context,
      favorite: _favourites,
      showPhoneCode: true,
      useSafeArea: true,
      moveAlongWithKeyboard: true,
      countryListTheme: CountryListThemeData(
        backgroundColor: context.colorSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
        bottomSheetHeight: MediaQuery.sizeOf(context).height * 0.8,
        textStyle: TextStyle(color: context.colorTextPrimary, fontSize: 16),
        searchTextStyle: TextStyle(color: context.colorTextPrimary, fontSize: 16),
        inputDecoration: InputDecoration(
          hintText: 'Search countries',
          prefixIcon: const Icon(Icons.search_rounded),
          filled: true,
          fillColor: context.colorPaper,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.medium),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      onSelect: (country) {
        setState(() {
          _country = country;
          _phoneError = null;
        });
        if (thenNext) _next();
      },
    );
  }

  Future<void> _next() async {
    switch (_step) {
      case _Step.use:
        setState(() => _step = _Step.country);
      case _Step.country:
        if (_country == null) return _pickCountry(thenNext: true);
        setState(() => _step = _Step.phone);
      case _Step.phone:
        await _savePhone();
      case _Step.security:
        setState(() => _step = _Step.done);
      case _Step.done:
        _finish();
    }
  }

  Future<void> _savePhone() async {
    final country = _country!;
    final phone = e164Phone(country.phoneCode, _phoneController.text);
    if (phone == null) {
      setState(() => _phoneError = 'Enter a valid ${country.name} phone number');
      return;
    }
    setState(() {
      _phoneError = null;
      _saving = true;
    });
    try {
      await ProfileService().saveContactDetails(country: country.name, phone: phone);
      // Only decides which Home they see, so never block on it.
      if (_use != null) await saveAccountUse(_use!).catchError((_) {});
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      setState(() => _step = _lockAvailable ? _Step.security : _Step.done);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("We couldn't save that. Check your connection and try again.")));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _turnOnLock() async {
    final ok = await _lock.enable();
    if (!mounted) return;
    if (ok) {
      setState(() => _step = _Step.done);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Unlock was not turned on. You can do it later in Profile.')));
    }
  }

  void _back() {
    final index = _steps.indexOf(_step);
    if (index > 0) setState(() => _step = _steps[index - 1]);
  }

  void _finish() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final index = _steps.indexOf(_step);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: context.colorPaper,
        body: SafeArea(
          child: Padding(
            padding: AppSpacing.pagePadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_step != _Step.done)
                  _Header(current: index, total: _steps.length, onBack: index > 0 ? _back : null),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(animation),
                        child: child,
                      ),
                    ),
                    child: KeyedSubtree(
                      key: ValueKey(_step),
                      child: switch (_step) {
                        _Step.use => _useStep(),
                        _Step.country => _countryStep(),
                        _Step.phone => _phoneStep(),
                        _Step.security => _securityStep(),
                        _Step.done => _doneStep(),
                      },
                    ),
                  ),
                ),
                ..._actions(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _actions() {
    switch (_step) {
      case _Step.use:
        return const [];
      case _Step.country:
        return [PrimaryButton(text: 'Continue', onPressed: _next)];
      case _Step.phone:
        return [PrimaryButton(text: _saving ? 'Saving…' : 'Continue', onPressed: _saving ? () {} : _next)];
      case _Step.security:
        return [
          PrimaryButton(text: 'Turn on unlock', onPressed: _turnOnLock),
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: TextButton(
              onPressed: _next,
              child: Text('Not now', style: TextStyle(color: context.colorTextSecondary)),
            ),
          ),
        ];
      case _Step.done:
        return [PrimaryButton(text: 'Go to Home', onPressed: _finish)];
    }
  }

  Widget _useStep() => ListView(
    children: [
      const SizedBox(height: AppSpacing.lg),
      _Title(
        _firstName.isEmpty
            ? 'Are you traveling, or running a business?'
            : 'Welcome, $_firstName.\nAre you traveling, or running a business?',
      ),
      const SizedBox(height: AppSpacing.xl),
      _useCard(AccountUse.travel, Icons.luggage_outlined, "I'm traveling", 'Pay for tours, stays, rides and food'),
      const SizedBox(height: AppSpacing.md),
      _useCard(AccountUse.business, Icons.storefront_outlined, 'I run a business', 'Get paid by travelers'),
    ],
  );

  Widget _useCard(AccountUse use, IconData icon, String title, String subtitle) => _Card(
    onTap: () {
      setState(() => _use = use);
      _next();
    },
    child: Row(
      children: [
        Icon(icon, size: 32, color: AppColors.accentInk),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTextStyles.title.copyWith(color: context.colorTextPrimary)),
              const SizedBox(height: 2),
              Text(subtitle, style: AppTextStyles.body.copyWith(color: context.colorTextSecondary)),
            ],
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: context.colorTextSecondary),
      ],
    ),
  );

  Widget _countryStep() {
    final country = _country;
    return ListView(
      children: [
        const SizedBox(height: AppSpacing.lg),
        _Title('Where do you live?'),
        const SizedBox(height: AppSpacing.sm),
        _Subtitle('Choose the country you live in. We use it when you verify your identity.'),
        const SizedBox(height: AppSpacing.xl),
        _Card(
          onTap: _pickCountry,
          child: Row(
            children: [
              Text(country?.flagEmoji ?? '🌍', style: const TextStyle(fontSize: 30)),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Country of residence',
                      style: AppTextStyles.caption.copyWith(color: context.colorTextSecondary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      country?.name ?? 'Choose your country',
                      style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600, color: context.colorTextPrimary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.expand_more_rounded, color: context.colorTextSecondary),
            ],
          ),
        ),
      ],
    );
  }

  Widget _phoneStep() {
    final country = _country!;
    return ListView(
      children: [
        const SizedBox(height: AppSpacing.lg),
        const _Title('Your phone number'),
        const SizedBox(height: AppSpacing.sm),
        const _Subtitle('So we can reach you about your account and payments.'),
        const SizedBox(height: AppSpacing.xl),
        _Card(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(AppRadius.small),
                onTap: _pickCountry,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                  child: Row(
                    children: [
                      Text(country.flagEmoji, style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 6),
                      Text(
                        '+${country.phoneCode}',
                        style: AppTextStyles.body.copyWith(
                          fontWeight: FontWeight.w600,
                          color: context.colorTextPrimary,
                        ),
                      ),
                      Icon(Icons.expand_more_rounded, size: 18, color: context.colorTextSecondary),
                    ],
                  ),
                ),
              ),
              Container(width: 1, height: 28, color: context.colorBorder),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _phoneController,
                  autofocus: true,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d\s\-()+]'))],
                  style: AppTextStyles.body.copyWith(fontSize: 18, letterSpacing: 0.5, color: context.colorTextPrimary),
                  onChanged: (_) {
                    if (_phoneError != null) setState(() => _phoneError = null);
                  },
                  onSubmitted: (_) => _next(),
                  decoration: InputDecoration(
                    hintText: country.example,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_phoneError != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(_phoneError!, style: const TextStyle(color: AppColors.error, fontSize: 14)),
        ],
      ],
    );
  }

  Widget _securityStep() {
    return ListView(
      children: [
        const SizedBox(height: AppSpacing.xxl),
        Center(
          child: Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.14), shape: BoxShape.circle),
            child: const Icon(Icons.fingerprint_rounded, size: 60, color: AppColors.accent),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        const _Title('Unlock with your fingerprint', center: true),
        const SizedBox(height: AppSpacing.sm),
        const _Subtitle(
          'Open KwanPay with your fingerprint or face instead of your password. '
          "Your phone's PIN works as a backup.",
          center: true,
        ),
      ],
    );
  }

  Widget _doneStep() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.6, end: 1),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutBack,
            builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
            child: Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(color: AppColors.success.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, size: 64, color: AppColors.success),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          _Title(_firstName.isEmpty ? "You're all set" : "You're all set, $_firstName", center: true),
          const SizedBox(height: AppSpacing.sm),
          _Subtitle(
            _use == AccountUse.business
                ? 'Next, register your business. We check every business before it can take payments.'
                : 'Next, tap Get free test money on Home, then try your first payment.',
            center: true,
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final int current;
  final int total;
  final VoidCallback? onBack;

  const _Header({required this.current, required this.total, this.onBack});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 40,
          child: onBack == null
              ? null
              : IconButton(
                  padding: EdgeInsets.zero,
                  alignment: Alignment.centerLeft,
                  icon: Icon(Icons.arrow_back_rounded, color: context.colorTextPrimary),
                  onPressed: onBack,
                  tooltip: 'Back',
                ),
        ),
        Expanded(
          child: Row(
            children: [
              for (var i = 0; i < total; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= current ? AppColors.accent : context.colorBorder,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text('${current + 1} of $total', style: AppTextStyles.caption.copyWith(color: context.colorTextSecondary)),
      ],
    );
  }
}

class _Title extends StatelessWidget {
  final String text;
  final bool center;
  const _Title(this.text, {this.center = false});

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: center ? TextAlign.center : TextAlign.start,
    style: AppTextStyles.headline.copyWith(fontSize: 28, height: 1.2, color: context.colorTextPrimary),
  );
}

class _Subtitle extends StatelessWidget {
  final String text;
  final bool center;
  const _Subtitle(this.text, {this.center = false});

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: center ? TextAlign.center : TextAlign.start,
    style: AppTextStyles.body.copyWith(height: 1.45, color: context.colorTextSecondary),
  );
}

class _Card extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  const _Card({required this.child, this.onTap, this.padding = const EdgeInsets.all(AppSpacing.md + 2)});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colorSurface,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.medium),
        onTap: onTap,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.medium),
            border: Border.all(color: context.colorBorder),
          ),
          child: child,
        ),
      ),
    );
  }
}
