import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/graphql_api.dart';
import 'guest_home_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _loading = false;

  Future<void> _loginGoogle() async {
    setState(() => _loading = true);
    String? pesanError;
    bool berhasil = false;
    try {
      final user = await AuthService.instance.signIn();
      berhasil = user != null;
      if (!berhasil) pesanError = 'Login Google dibatalkan atau gagal';
    } on ApiException catch (e) {
      pesanError = e.message;
    }
    if (!mounted) return;
    setState(() => _loading = false);

    if (berhasil) {
      Navigator.pushReplacementNamed(context, '/home');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pesanError ?? 'Login gagal'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.pool, size: 100, color: Colors.blueAccent),
              const SizedBox(height: 24),
              Text(
                'Selamat Datang di Billiard',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text('Reservasi Meja Anda Kini Lebih Mudah', textAlign: TextAlign.center),
              const SizedBox(height: 48),
              ElevatedButton.icon(
                onPressed: _loading ? null : _loginGoogle,
                icon: _loading
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.login),
                label: Text(_loading ? 'Memproses...' : 'Sign In with Google'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _loading
                    ? null
                    : () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(builder: (context) => const GuestHomePage()),
                        );
                      },
                child: const Text('Lanjutkan sebagai Tamu', style: TextStyle(color: Colors.grey)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
