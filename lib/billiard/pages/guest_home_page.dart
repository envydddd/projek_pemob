import 'package:flutter/material.dart';

import '../models/lantai.dart';
import '../services/catalog_service.dart';
import 'guest_detail_page.dart';

/// Mode tamu: hanya boleh MELIHAT meja dan jadwal. Tidak ada reservasi, riwayat, maupun akun.
class GuestHomePage extends StatefulWidget {
  const GuestHomePage({super.key});

  @override
  State<GuestHomePage> createState() => _GuestHomePageState();
}

class _GuestHomePageState extends State<GuestHomePage> {
  late Future<List<Lantai>> _future;
  int? _lantaiId;

  @override
  void initState() {
    super.initState();
    _future = CatalogService.fetchLantai();
  }

  void _muatUlang() => setState(() => _future = CatalogService.fetchLantai());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: const Icon(Icons.person_outline, color: Colors.white),
        title: const Text('Menu Utama Guest', style: TextStyle(color: Colors.white, fontSize: 18)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pushReplacementNamed(context, '/'),
            child: const Text('Login'),
          ),
        ],
      ),
      body: FutureBuilder<List<Lantai>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${snapshot.error}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: _muatUlang, child: const Text('Coba Lagi')),
                  ],
                ),
              ),
            );
          }
          final data = snapshot.data ?? [];
          if (data.isEmpty) {
            return const Center(child: Text('Belum ada lantai yang aktif.', style: TextStyle(color: Colors.white)));
          }
          final lantai = data.firstWhere((l) => l.id == _lantaiId, orElse: () => data.first);
          final contoh = lantai.meja.isNotEmpty ? lantai.meja.first : null;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Pilih Lokasi', style: TextStyle(color: Colors.white, fontSize: 14)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: const Color(0xFF172033), borderRadius: BorderRadius.circular(4)),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: lantai.id,
                      isExpanded: true,
                      dropdownColor: const Color(0xFF172033),
                      style: const TextStyle(color: Colors.white),
                      icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white),
                      items: data.map((l) => DropdownMenuItem(value: l.id, child: Text(l.nama))).toList(),
                      onChanged: (v) => setState(() => _lantaiId = v),
                    ),
                  ),
                ),
                if (contoh != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFF5B4A4A), borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text('Spesifikasi Meja\n${contoh.spesifikasiMeja}',
                              style: const TextStyle(color: Colors.white, fontSize: 10)),
                        ),
                        Expanded(
                          child: Text('Spesifikasi Stick\n${contoh.spesifikasiStik}',
                              style: const TextStyle(color: Colors.white, fontSize: 10)),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                if (lantai.meja.isEmpty)
                  const Center(child: Text('Belum ada meja aktif di lantai ini.', style: TextStyle(color: Colors.white70)))
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: lantai.meja.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 20,
                      mainAxisSpacing: 20,
                      childAspectRatio: 1.4,
                    ),
                    itemBuilder: (context, index) {
                      final meja = lantai.meja[index];
                      return InkWell(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => GuestDetailPage(mejaData: meja, lantaiNama: lantai.nama)),
                          );
                        },
                        child: Container(
                          decoration: const BoxDecoration(color: Colors.green),
                          child: Center(
                            child: Text(meja.nama, style: const TextStyle(color: Colors.white, fontSize: 16)),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
