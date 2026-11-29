import 'package:flutter/widgets.dart';

import '../../../core/models/profile_model.dart';
import '../../../core/services/profile_service.dart';
import '../../navigation/main_navigation_screen.dart';
import 'finish_setup_screen.dart';

/// Someone without a country or phone number hasn't finished setting up.
bool needsSetup(ProfileModel profile) =>
    profile.country.trim().isEmpty || profile.phone.trim().isEmpty;

/// Where a signed-in, verified person lands: the setup steps once, then
/// Home. If the profile can't be read (no signal), go Home rather than
/// block them; setup comes back next time.
Future<Widget> screenAfterSignIn() async {
  try {
    final profile = await ProfileService().getProfile();
    if (profile != null && needsSetup(profile)) {
      return FinishSetupScreen(profile: profile);
    }
  } catch (_) {}
  return const MainNavigationScreen();
}
