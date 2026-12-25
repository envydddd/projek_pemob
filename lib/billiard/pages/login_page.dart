import 'package:flutter/material.dart';

import '../models/app_user.dart';
import '../services/auth_service.dart';
import '../services/graphql_api.dart';
import 'guest_home_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _namaController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _modeDaftar = false; // false = Masuk, true = Daftar
  bool _sembunyikanPassword = true;
  bool _loading = false;

  @override
  void dispose() {
    _namaController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Menjalankan salah satu cara login, lalu pindah ke halaman utama jika berhasil.
  Future<void> _jalankan(Future<AppUser?> Function() aksi, {required String pesanGagal}) async {
    setState(() => _loading = true);
    String? pesanError;
    bool berhasil = false;
    try {
      final user = await aksi();
      berhasil = user != null;
      if (!berhasil) pesanError = pesanGagal;
    } on ApiException catch (e) {
      pesanError = e.message;
    }
    if (!mounted) return;
    setState(() => _loading = false);

    if (berhasil) {
      Navigator.pushReplacementNamed(context, '/home');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pesanError ?? pesanGagal), backgroundColor: Colors.red),
      );
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (_modeDaftar) {
      _jalankan(
        () => AuthService.instance.registerWithPassword(_namaController.text.trim(), email, password),
        pesanGagal: 'Pendaftaran gagal',
      );
    } else {
      _jalankan(
        () => AuthService.instance.signInWithPassword(email, password),
        pesanGagal: 'Login gagal',
      );
    }
  }

  void _loginGoogle() {
    _jalankan(() => AuthService.instance.signIn(), pesanGagal: 'Login Google dibatalkan atau gagal');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.pool, size: 80, color: Colors.blueAccent),
                  const SizedBox(height: 16),
                  Text(
                    'Selamat Datang di Billiard',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text('Reservasi Meja Anda Kini Lebih Mudah', textAlign: TextAlign.center),
                  const SizedBox(height: 32),
                  if (_modeDaftar) ...[
                    TextFormField(
                      controller: _namaController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama Lengkap',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (v) => (v ?? '').trim().length < 2 ? 'Nama minimal 2 karakter' : null,
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email (Gmail)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: (v) {
                      final email = (v ?? '').trim();
                      if (email.isEmpty) return 'Email wajib diisi';
                      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) return 'Format email tidak valid';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _sembunyikanPassword,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      helperText: _modeDaftar ? 'Minimal 8 karakter' : null,
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(_sembunyikanPassword ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _sembunyikanPassword = !_sembunyikanPassword),
                      ),
                    ),
                    validator: (v) {
                      final password = v ?? '';
                      if (password.isEmpty) return 'Password wajib diisi';
                      if (_modeDaftar && password.length < 8) return 'Password minimal 8 karakter';
                      return null;
                    },
                    onFieldSubmitted: (_) => _loading ? null : _submit(),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _loading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                      backgroundColor: Colors.blueAccent,
                      foregroundColor: Colors.white,
                    ),
                    child: _loading
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_modeDaftar ? 'Daftar' : 'Masuk', style: const TextStyle(fontSize: 16)),
                  ),
                  TextButton(
                    onPressed: _loading ? null : () => setState(() => _modeDaftar = !_modeDaftar),
                    child: Text(_modeDaftar ? 'Sudah punya akun? Masuk' : 'Belum punya akun? Daftar'),
                  ),
                  const SizedBox(height: 4),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text('atau', style: TextStyle(color: Colors.grey)),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _loading ? null : _loginGoogle,
                    icon: const Icon(Icons.login),
                    label: const Text('Lanjutkan dengan Google'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 8),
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
        ),
      ),
    );
  }
}
