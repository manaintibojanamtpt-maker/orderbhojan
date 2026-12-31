import 'dart:async';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:path_provider/path_provider.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'app/app.dart';
import 'core/di/injection.dart';
import 'core/services/push_notification_service.dart';

Future<void> main() async {
  unawaited(runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();

    // 1. Edge-to-Edge System Bar & Tablet-Responsive Orientations (non-blocking)
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    unawaited(SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]));

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );

    // 2. Run independent startup I/O in parallel to reduce main-thread stalls
    final storageDirFuture = kIsWeb
        ? Future<Directory>.value(HydratedStorage.webStorageDirectory)
        : getApplicationSupportDirectory();
    final sharedPrefsFuture = SharedPreferences.getInstance();
    final firebaseFuture = Firebase.initializeApp().then((_) => true).catchError(
      (Object e, StackTrace stack) {
        debugPrint(
            '[FirebaseInitWarning] Failed to initialize Firebase: $e\n$stack');
        return false;
      },
    );

    final results = await Future.wait([
      storageDirFuture,
      sharedPrefsFuture,
      firebaseFuture,
    ]);
    final Directory storageDir = results[0] as Directory;
    final SharedPreferences sharedPrefs = results[1] as SharedPreferences;
    final bool firebaseReady = results[2] as bool;

    if (!sl.isRegistered<SharedPreferences>()) {
      sl.registerSingleton<SharedPreferences>(sharedPrefs);
    }

    HydratedBloc.storage = await HydratedStorage.build(
      storageDirectory: storageDir,
    );

    if (firebaseReady && !kIsWeb) {
      FlutterError.onError =
          FirebaseCrashlytics.instance.recordFlutterFatalError;
      FirebaseMessaging.onBackgroundMessage(
          firebaseMessagingBackgroundHandler);
    }

    // 4. Initialize Dependency Injection Service Locator
    await configureDependencies(firebaseInitialized: firebaseReady);

    if (firebaseReady && !kIsWeb && sl.isRegistered<PushNotificationService>()) {
      unawaited(sl<PushNotificationService>().initialize());
    }

    runApp(const OrderBhojanApp());
  }, (error, stack) {
    if (kReleaseMode) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    } else {
      debugPrint('[UncaughtZonedError]: $error\n$stack');
    }
  }));
}
