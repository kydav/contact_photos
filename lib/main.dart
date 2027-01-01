import 'dart:async';

import 'package:contact_photos/home_page.dart';
import 'package:contact_photos/screens/intro/intro_carousel_screen.dart';
import 'package:contact_photos/services/preferences_service.dart';
import 'package:contact_photos/services/purchase_service.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/cupertino.dart' // ignore: deprecated_member_use
    as legacy show DefaultCupertinoLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:liquid_glass_widgets/liquid_glass_setup.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      final initialBrightness =
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
      SystemChrome.setSystemUIOverlayStyle(
        initialBrightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      );
      await Firebase.initializeApp();

      // Only release builds report to Crashlytics, so development runs don't
      // show up as crashes.
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
        kReleaseMode,
      );

      // App Check: Firebase rejects AI Logic (Gemini) requests without a
      // valid token from Nov 2, 2026. App Attest on iOS (15.0+, so no
      // DeviceCheck fallback needed) and Play Integrity on Android; the debug
      // providers in debug builds (register their tokens in the console).
      await FirebaseAppCheck.instance.activate(
        providerApple: kDebugMode
            ? const AppleDebugProvider()
            : const AppleAppAttestProvider(),
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
      );

      FlutterError.onError =
          FirebaseCrashlytics.instance.recordFlutterFatalError;

      await PreferencesService.syncFromFirestoreIfNeeded();
      await LiquidGlassWidgets.initialize();
      PurchaseService.instance.initialize();
      // final prefs = await SharedPreferences.getInstance();
      // final isFirstRun = prefs.getBool('app_installed') == null;
      // if (isFirstRun) {
      //   await const FlutterSecureStorage()
      //       .deleteAll(); // clear leftover keychain
      //   await prefs.setBool('app_installed', true);
      // }
      runApp(LiquidGlassWidgets.wrap(
        child: const MyApp(),
        adaptiveQuality: true,
      ));
    },
    (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    },
  );
}

class MyApp extends HookWidget {
  const MyApp({
    this.initialIntroShown,
    super.key,
  });

  final bool? initialIntroShown;

  @override
  Widget build(BuildContext context) {
    final introShown = useState<bool?>(null);

    useEffect(() {
      if (initialIntroShown != null) {
        introShown.value = initialIntroShown;
        return null;
      }

      Future<void> loadIntroShown() async {
        introShown.value = await PreferencesService.hasShownIntro();
      }

      unawaited(loadIntroShown());
      return null;
    }, const []);

    final Widget home;
    if (introShown.value == null) {
      home = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (introShown.value ?? false) {
      home = const HomePage();
    } else {
      home = IntroCarouselScreen(
        onFinished: () async {
          await PreferencesService.setIntroShown(value: true);
          introShown.value = true;
        },
      );
    }

    return MaterialApp(
      title: 'Contact Photos',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
        dialogTheme: const DialogThemeData(barrierColor: Colors.black54),
        bottomSheetTheme:
            const BottomSheetThemeData(modalBarrierColor: Colors.black54),
        appBarTheme: const AppBarTheme(
          systemOverlayStyle: SystemUiOverlayStyle.dark,
        ),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.deepPurpleAccent, brightness: Brightness.dark),
        useMaterial3: true,
        dialogTheme: const DialogThemeData(barrierColor: Colors.black54),
        bottomSheetTheme:
            const BottomSheetThemeData(modalBarrierColor: Colors.black54),
        appBarTheme: const AppBarTheme(
          systemOverlayStyle: SystemUiOverlayStyle.light,
        ),
      ),
      // liquid_glass_widgets' text fields still use Flutter's old built-in
      // Cupertino library, whose cut/copy/paste menu needs its own strings.
      localizationsDelegates: const [
        legacy.DefaultCupertinoLocalizations.delegate,
      ],
      home: home,
    );
  }
}
