import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/models/profile_model.dart';
import '../../../core/services/profile_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/kwan_text_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../onboarding/setup/phone_rules.dart';

class EditProfileScreen extends StatefulWidget {
  final ProfileModel profile;

  const EditProfileScreen({super.key, required this.profile});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController nameController;
  late final TextEditingController phoneController;
  Country? _country;
  bool isSaving = false;

  @override
  void initState() {
    super.initState();
    nameController = TextEditingController(text: widget.profile.fullName);
    _country = Country.tryParse(widget.profile.country.trim());
    var phone = widget.profile.phone;
    final code = _country?.phoneCode;
    if (code != null && phone.startsWith('+$code')) phone = phone.substring(code.length + 1);
    phoneController = TextEditingController(text: phone);
  }

  @override
  void dispose() {
    nameController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  void _show(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  void _pickCountry() {
    showCountryPicker(
      context: context,
      favorite: const ['GH', 'NG', 'KE', 'ZA', 'GB', 'US'],
      showPhoneCode: true,
      useSafeArea: true,
      onSelect: (country) => setState(() => _country = country),
    );
  }

  Future<void> saveProfile() async {
    final name = nameController.text.trim();
    final country = _country;
    if (name.isEmpty) return _show('Enter your full name.');
    if (country == null) return _show('Choose your country.');
    final phone = e164Phone(country.phoneCode, phoneController.text);
    if (phone == null) return _show('Enter a valid ${country.name} phone number.');

    setState(() => isSaving = true);
    try {
      await ProfileService().updateProfile(fullName: name, phone: phone, country: country.name);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (_) {
      _show("We couldn't save your changes. Check your connection and try again.");
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final country = _country;
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: AppSpacing.pagePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),
              const Text('Update Your Profile', style: AppTextStyles.headline),
              const SizedBox(height: 10),
              const Text('Keep your personal information up to date.', style: AppTextStyles.body),
              const SizedBox(height: 40),
              KwanTextField(
                label: 'Full Name',
                icon: Icons.person_outline,
                controller: nameController,
              ),
              const SizedBox(height: 20),
              InkWell(
                onTap: _pickCountry,
                borderRadius: BorderRadius.circular(18),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Country',
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(country?.flagEmoji ?? '🌍', style: const TextStyle(fontSize: 22)),
                    ),
                    suffixIcon: const Icon(Icons.expand_more_rounded),
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  child: Text(country?.name ?? 'Choose your country', style: AppTextStyles.body),
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Phone Number',
                  prefixText: country == null ? null : '+${country.phoneCode} ',
                  prefixIcon: const Icon(Icons.phone_outlined),
                  hintText: country?.example,
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
                ),
              ),
              const SizedBox(height: 50),
              isSaving
                  ? const Center(child: CircularProgressIndicator())
                  : PrimaryButton(text: 'Save Changes', onPressed: saveProfile),
            ],
          ),
        ),
      ),
    );
  }
}
