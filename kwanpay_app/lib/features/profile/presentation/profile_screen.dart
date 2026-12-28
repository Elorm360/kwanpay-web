import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_links.dart';
import '../../../core/models/profile_model.dart';
import '../../../core/providers/test_dollars_provider.dart';
import '../../../core/providers/wallet_dashboard_provider.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/kyc_service.dart';
import '../../../core/services/people_service.dart';
import '../../people/choose_tag_screen.dart';
import '../../kyc/presentation/limits_screen.dart';
import '../../../core/services/profile_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/theme_colors.dart';
import '../../auth/presentation/forgot_password_screen.dart';
import '../../onboarding/onboarding_screen.dart';
import '../../../core/services/app_lock_service.dart';
import '../widgets/app_lock_tile.dart';
import '../widgets/logout_button.dart';
import '../widgets/profile_header.dart';
import '../widgets/profile_info_card.dart';
import '../widgets/profile_section.dart';
import '../widgets/profile_tile.dart';
import 'edit_profile_screen.dart';
import '../../feedback/feedback_screen.dart';
import 'payment_methods_screen.dart';
import '../../business/data/business_models.dart';
import '../../business/data/business_service.dart';
import '../../business/presentation/business_home_screen.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  ProfileModel? profile;
  bool isLoading = true;
  OwnedBusiness? _business;

  @override
  void initState() {
    super.initState();
    loadProfile();
    _loadBusiness();
  }

  Future<void> loadProfile() async {
    ProfileModel? result;
    try {
      result = await ProfileService().getProfile();
    } catch (_) {
      // Show what we have; the header falls back to the account email.
    }

    if (!mounted) return;

    setState(() {
      profile = result;
      isLoading = false;
    });
  }

  /// The business this person owns, if any. Quietly skipped on errors:
  /// the tile then simply offers to set one up.
  Future<void> _loadBusiness() async {
    try {
      final business = await BusinessService().myBusiness();
      if (mounted) setState(() => _business = business);
    } catch (_) {}
  }

  String _businessSubtitle(OwnedBusiness business) => switch (business.status) {
    'approved' => 'Approved · ask for payments',
    'pending' => 'In review',
    'rejected' => 'Not approved',
    'suspended' => 'Payments paused',
    _ => business.status,
  };

  Future<void> _open(String url) async {
    final opened = await AppLinks.open(url);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the page. Try again.')),
      );
    }
  }

  Future<void> _navigateToEditProfile() async {
    if (profile == null) return;

    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(profile: profile!),
      ),
    );

    if (updated == true) {
      // Reload profile so changes show immediately
      loadProfile();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(walletDashboardProvider);
    final kyc = ref.watch(kycStatusProvider).valueOrNull;
    final tag = ref.watch(myTagProvider);
    final defaultMethod = dashboard.defaultPaymentMethod;

    return Scaffold(
      backgroundColor: context.colorPaper,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(
            top: AppSpacing.lg,
            bottom: AppSpacing.xxl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ──────────────────────────────────
              ProfileHeader(
                userName: isLoading
                    ? "Loading..."
                    : profile?.fullName ?? "Traveller",
                tag: tag.valueOrNull,
                tierName: kyc?.tierName ?? 'Basic',
              ),
              const SizedBox(height: AppSpacing.lg),

              // ── Personal Information ────────────────────
              ProfileInfoCard(
                profile: profile,
                isLoading: isLoading,
              ),
              const SizedBox(height: AppSpacing.sm),
              // ── Edit Profile Button ────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                // A minimum, not a fixed height, so large system text
                // sizes do not clip the label.
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _navigateToEditProfile(),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text("Edit profile"),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.medium),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // ── Wallet ──────────────────────────────────
              ProfileSection(
                title: "WALLET",
                children: [
                  ProfileTile(
                    icon: Icons.speed_rounded,
                    title: "Limits and verification",
                    subtitle: kyc == null
                        ? "See what you can send"
                        : kyc.underReview
                            ? "ID being checked"
                            : kyc.idVerified
                                ? "ID verified"
                                : "Verify your ID to raise limits",
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LimitsScreen(),
                        ),
                      );
                      ref.invalidate(kycStatusProvider);
                    },
                  ),
                  ProfileTile(
                    icon: Icons.alternate_email_rounded,
                    title: "Your KwanPay tag",
                    subtitle: tag.valueOrNull != null
                        ? "@${tag.valueOrNull}"
                        : tag.hasError
                            ? "Couldn't load. Tap to try again"
                            : tag.isLoading
                                ? "Loading..."
                                : "Choose how friends pay you",
                    onTap: tag.hasError
                        ? () => ref.invalidate(myTagProvider)
                        : !tag.hasValue
                            ? null
                            : () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChooseTagScreen(current: tag.value),
                                  ),
                                ),
                  ),
                  ProfileTile(
                    icon: Icons.link_outlined,
                    title: "Payment methods",
                    subtitle: defaultMethod == null
                        ? "Add Mobile Money"
                        : "${defaultMethod.network.name} · ${defaultMethod.displayNumber}",
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PaymentMethodsScreen(),
                        ),
                      );
                      await ref
                          .read(walletDashboardProvider.notifier)
                          .refresh();
                    },
                  ),
                ],
              ),

              // ── Business ────────────────────────────────
              ProfileSection(
                title: "BUSINESS",
                children: [
                  ProfileTile(
                    icon: Icons.storefront_outlined,
                    title: _business?.name ?? "Take payments with KwanPay",
                    subtitle: _business == null
                        ? "For tours, stays, transport and restaurants"
                        : _businessSubtitle(_business!),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const BusinessHomeScreen(),
                        ),
                      );
                      _loadBusiness();
                    },
                  ),
                ],
              ),

              // ── Security ────────────────────────────────
              ProfileSection(
                title: "SECURITY",
                children: [
                  const AppLockTile(),
                  ProfileTile(
                    icon: Icons.lock_outline_rounded,
                    title: "Change password",
                    subtitle: "We'll email you a code to set a new one",
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ForgotPasswordScreen(
                          initialEmail: profile?.email,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              // ── Help ────────────────────────────────────
              ProfileSection(
                title: "HELP",
                children: [
                  ProfileTile(
                    icon: Icons.help_outline_rounded,
                    title: "Questions and answers",
                    onTap: () => _open(AppLinks.faq),
                  ),
                  ProfileTile(
                    icon: Icons.chat_outlined,
                    title: "Contact us",
                    subtitle: "A real person reads every message",
                    onTap: () => _open(AppLinks.contact),
                  ),
                  ProfileTile(
                    icon: Icons.rate_review_outlined,
                    title: "Send feedback",
                    subtitle: "Report a problem or share an idea",
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const FeedbackScreen(screen: "profile")),
                    ),
                  ),
                ],
              ),

              // ── About ───────────────────────────────────
              ProfileSection(
                title: "ABOUT",
                children: [
                  ProfileTile(
                    icon: Icons.privacy_tip_outlined,
                    title: "Privacy policy",
                    onTap: () => _open(AppLinks.privacy),
                  ),
                  ProfileTile(
                    icon: Icons.description_outlined,
                    title: "Terms of use",
                    onTap: () => _open(AppLinks.terms),
                  ),
                  const ProfileTile(
                    icon: Icons.info_outline_rounded,
                    title: "Version",
                    subtitle: AppLinks.appVersion,
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.lg),

              // ── Logout ──────────────────────────────────
              LogoutButton(
                onLogout: () async {
                  await AuthService().signOut();
                  // Unlock belongs to the session; the next sign-in sets it again.
                  await AppLockService().disable();
                  // Belt and braces with the dashboard's own sign-out reset.
                  ref.invalidate(walletDashboardProvider);
                  ref.invalidate(testDollarsProvider);
                  if (!context.mounted) return;
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const OnboardingScreen(),
                    ),
                    (route) => false,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
