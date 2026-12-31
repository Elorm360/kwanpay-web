import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/services/secure_session_storage.dart';
import 'core/services/stellar/stellar_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/utils/trip_link.dart';
import 'core/widgets/app_lock_gate.dart';
import 'core/widgets/phone_width.dart';
import 'features/splash/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The Geist font is bundled under the SIL Open Font License, which must
  // ship with it; this lists it on the app's licences page.
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/geist/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Geist font'], text);
  });

  if (kIsWeb) {
    // Built in by tool/build_web.sh: many hosts refuse to serve a file
    // called .env. Both values are public.
    dotenv.loadFromString(
      envString: 'SUPABASE_URL=${const String.fromEnvironment('SUPABASE_URL')}\n'
          'SUPABASE_ANON_KEY=${const String.fromEnvironment('SUPABASE_ANON_KEY')}',
    );
  } else {
    await dotenv.load(fileName: '.env');
  }

  StellarService().validateConfiguration();

  final supabaseUrl = dotenv.env['SUPABASE_URL']!;
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: dotenv.env['SUPABASE_ANON_KEY']!,
    authOptions: FlutterAuthClientOptions(
      localStorage: SecureSessionStorage(
        persistSessionKey: SecureSessionStorage.keyFor(supabaseUrl),
      ),
    ),
  );

  await _startCrashReporting();
  unawaited(listenForTripLinks());

  runApp(const ProviderScope(child: KwanPayApp()));
}

/// Crash reports go to Firebase Crashlytics (project "kwanpay") from release
/// builds on Android. Reports carry the Supabase user ID, never a name,
/// email or balance, so a tester's crash can be matched to their feedback.
/// If Firebase can't start, the app still runs without crash reporting.
Future<void> _startCrashReporting() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await Firebase.initializeApp();
    final crashlytics = FirebaseCrashlytics.instance;
    await crashlytics.setCrashlyticsCollectionEnabled(kReleaseMode);

    FlutterError.onError = crashlytics.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      crashlytics.recordError(error, stack, fatal: true);
      return true;
    };

    final auth = Supabase.instance.client.auth;
    unawaited(crashlytics.setUserIdentifier(auth.currentUser?.id ?? ''));
    auth.onAuthStateChange.listen((state) {
      unawaited(crashlytics.setUserIdentifier(state.session?.user.id ?? ''));
    });
  } catch (error) {
    debugPrint('Crash reporting is off: $error');
  }
}

final _navigatorKey = GlobalKey<NavigatorState>();

class KwanPayApp extends ConsumerWidget {
  const KwanPayApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: "KwanPay",
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      navigatorKey: _navigatorKey,
      builder: (context, child) {
        final app = AppLockGate(
          navigatorKey: _navigatorKey,
          child: child ?? const SizedBox.shrink(),
        );
        return kIsWeb ? PhoneWidth(child: app) : app;
      },
      home: const SplashScreen(),
    );
  }
}
