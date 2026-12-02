import 'theme/app_theme.dart';
import 'services/notification_listener_service.dart';
import 'services/notification_router.dart';
import 'services/local_notification_service.dart';
import 'services/update_service.dart';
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
import 'services/softskill_service.dart';
import 'theme/theme_provider.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_localizations.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Alokasi memori cache gambar HP agar 60+ foto linimasa tidak pernah reload saat discroll
  PaintingBinding.instance.imageCache.maximumSize = 500;
  PaintingBinding.instance.imageCache.maximumSizeBytes =
      200 * 1024 * 1024; // 200 MB
  await Supabase.initialize(
    url: 'https://api.perpusstielm.my.id',
    publishableKey:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyAgCiAgICAicm9sZSI6ICJhbm9uIiwKICAgICJpc3MiOiAic3VwYWJhc2UtZGVtbyIsCiAgICAiaWF0IjogMTY0MTc2OTIwMCwKICAgICJleHAiOiAxNzk5NTM1NjAwCn0.dc_X5iR_VP_qT0zsiyj_I_OZ2T9FtRU2BBNWN8Bu4GE',
  );
  await initializeDateFormatting('id_ID', null);

  try {
    await LocalNotificationService.initialize();
    NotificationListenerService.startListening();
  } catch (e) {
    debugPrint('Notification init error: $e');
  }

  runApp(const LaifaApp());

  // Periksa rilis baru setelah splash selesai (1,2 dtk) dan navigator siap.
  // Dijalankan tanpa await supaya startup tidak pernah tertahan jaringan.
  Future.delayed(const Duration(seconds: 4), UpdateService.autoCheck);
}

class LaifaApp extends StatefulWidget {
  const LaifaApp({super.key});

  @override
  State<LaifaApp> createState() => _LaifaAppState();
}

class _LaifaAppState extends State<LaifaApp>
    with WidgetsBindingObserver {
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
        ChangeNotifierProvider(create: (_) => SoftskillService()),
      ],
      child: Consumer2<ThemeProvider, SettingsService>(
        builder: (context, themeProvider, settingsService, child) {
          return MaterialApp(
            title: 'LAIFA',
            debugShowCheckedModeBanner: false,
            // Dipakai notifikasi untuk membuka layar dari luar pohon widget —
            // lihat NotificationRouter.
            navigatorKey: NotificationRouter.navigatorKey,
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
