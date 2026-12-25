import 'package:flutter/material.dart';
import 'billiard/pages/login_page.dart';
import 'billiard/pages/shell_page.dart';
import 'billiard/services/auth_service.dart';
import 'billiard/services/graphql_api.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Menyiapkan Google, memulihkan sesi login yang tersimpan, dan memperpanjang token.
  await AuthService.instance.init();

  // Jika server menolak token (kedaluwarsa/tidak valid) saat aplikasi dipakai:
  // keluar dari sesi lalu kembali ke halaman login.
  GraphQLApi.instance.onUnauthorized = () async {
    await AuthService.instance.signOut();
    navigatorKey.currentState?.pushNamedAndRemoveUntil('/', (route) => false);
    scaffoldMessengerKey.currentState?.showSnackBar(
      const SnackBar(content: Text('Sesi berakhir. Silakan login kembali.')),
    );
  };

  runApp(const BilliardApp());
}

class BilliardApp extends StatelessWidget {
  const BilliardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Reservasi Billiard',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        colorSchemeSeed: Colors.blueAccent,
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1E293B),
          centerTitle: true,
        ),
      ),
      // Sudah login sebelumnya -> langsung ke halaman utama, tidak perlu login lagi
      initialRoute: AuthService.instance.isLoggedIn ? '/home' : '/',
      routes: {
        '/': (context) => const LoginPage(),
        '/home': (context) => const ShellPage(),
      },
    );
  }
}
