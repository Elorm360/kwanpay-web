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
import 'core/widgets/app_lock_gate.dart';
import 'features/splash/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The Geist font is bundled under the SIL Open Font License, which must
  // ship with it; this lists it on the app's licences page.
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/geist/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Geist font'], text);
  });

  await dotenv.load(fileName: '.env');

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

  runApp(const ProviderScope(child: KwanPayApp()));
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
      builder: (context, child) => AppLockGate(
        navigatorKey: _navigatorKey,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const SplashScreen(),
    );
  }
}
