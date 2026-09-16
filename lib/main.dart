import 'theme/app_theme.dart';
import 'services/notification_listener_service.dart';
import 'services/local_notification_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/splash_screen.dart';
import 'services/book_service.dart';
import 'services/auth_service.dart';
import 'services/settings_service.dart';
import 'services/borrowing_service.dart';
import 'services/admin_service.dart';
import 'services/admin_book_service.dart';
import 'services/admin_member_service.dart';
import 'services/announcement_service.dart';
import 'theme/theme_provider.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_localizations.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://vvgtijznwxmypqkawues.supabase.co',
    publishableKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZ2Z3Rpanpud3hteXBxa2F3dWVzIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODkwMTgzOTEsImV4cCI6MjEwNDU5NDM5MX0.hCRvPAF9tohUQpWHVnB7w5G0aF7ba7PcJluJl6z0mOM',
  );
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);

  try {
    await Firebase.initializeApp();
    await LocalNotificationService.initialize();
    NotificationListenerService.startListening();
  } catch (e) {
    debugPrint('Firebase init error (ignored): $e');
  }

  runApp(const PerpusSTIELMApp());
}

class PerpusSTIELMApp extends StatefulWidget {
  const PerpusSTIELMApp({super.key});

  @override
  State<PerpusSTIELMApp> createState() => _PerpusSTIELMAppState();
}

class _PerpusSTIELMAppState extends State<PerpusSTIELMApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    debugPrint('📱 App Lifecycle State: $state');
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => AuthService()),
        ChangeNotifierProvider(create: (_) => BookService()),
        ChangeNotifierProvider(create: (_) => SettingsService()),
        ChangeNotifierProvider(create: (_) => BorrowingService()),
        ChangeNotifierProvider(create: (_) => AdminService()),
        ChangeNotifierProvider(create: (_) => AdminBookService()),
        ChangeNotifierProvider(create: (_) => AdminMemberService()),
        ChangeNotifierProvider(create: (_) => AnnouncementService()),
      ],
      child: Consumer2<ThemeProvider, SettingsService>(
        builder: (context, themeProvider, settingsService, child) {
          return MaterialApp(
            title: 'Perpus STIELM',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeProvider.themeMode,
            locale: Locale(settingsService.language),
            supportedLocales: const [
              Locale('en'),
              Locale('id'),
            ],
            localizationsDelegates: const [
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const SplashScreen(),
            builder: (context, child) {
              return MediaQuery(
                data: MediaQuery.of(context),
                child: SafeArea(
                  top: false,
                  left: false,
                  right: false,
                  bottom: true,
                  child: child ?? const SizedBox(),
                ),
              );
            },
          );
        },
      ),
    );
  }
}







