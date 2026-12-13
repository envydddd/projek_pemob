import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/graphql_api.dart';

class AkunTab extends StatefulWidget {
  const AkunTab({super.key});

  @override
  State<AkunTab> createState() => _AkunTabState();
}

class _AkunTabState extends State<AkunTab> {
  final _waController = TextEditingController();
  bool _menyimpan = false;

  @override
  void initState() {
    super.initState();
    _waController.text = AuthService.instance.user?.phone ?? '';
  }

  @override
  void dispose() {
    _waController.dispose();
    super.dispose();
  }

  Future<void> _simpanProfil() async {
    setState(() => _menyimpan = true);
    try {
      await AuthService.instance.updatePhone(_waController.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil berhasil diperbarui!'), backgroundColor: Colors.green),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  Future<void> _logout() async {
    await AuthService.instance.signOut();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/');
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.user;
    final photoUrl = user?.photoUrl;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil Pengguna')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: CircleAvatar(
              radius: 50,
              backgroundColor: Colors.blueAccent,
              backgroundImage: photoUrl != null ? NetworkImage(photoUrl) : null,
              child: photoUrl == null ? const Icon(Icons.person, size: 50, color: Colors.white) : null,
            ),
          ),
          const SizedBox(height: 32),
          TextFormField(
            initialValue: user?.name ?? 'Pengguna',
            decoration: const InputDecoration(
              labelText: 'Nama Lengkap',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.person_outline),
            ),
            readOnly: true,
          ),
          const SizedBox(height: 16),
          TextFormField(
            initialValue: user?.email ?? '-',
            decoration: const InputDecoration(
              labelText: 'Email Gmail',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.email_outlined),
            ),
            readOnly: true,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _waController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Nomor WhatsApp',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.phone_android),
            ),
          ),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: _menyimpan ? null : _simpanProfil,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(double.infinity, 50),
              backgroundColor: Colors.blueAccent,
              foregroundColor: Colors.white,
            ),
            child: Text(_menyimpan ? 'Menyimpan...' : 'Simpan Perubahan', style: const TextStyle(fontSize: 16)),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _logout,
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            label: const Text('Keluar Akun (Logout)', style: TextStyle(color: Colors.redAccent)),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 50),
              side: const BorderSide(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
  }
}
