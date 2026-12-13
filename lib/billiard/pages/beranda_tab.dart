import 'package:flutter/material.dart';

import '../models/lantai.dart';
import '../services/auth_service.dart';
import '../services/catalog_service.dart';
import 'detail_reservasi_page.dart';

class BerandaTab extends StatefulWidget {
  const BerandaTab({super.key});

  @override
  State<BerandaTab> createState() => _BerandaTabState();
}

class _BerandaTabState extends State<BerandaTab> {
  late Future<List<Lantai>> _futureLantai;
  int? _lantaiId;

  @override
  void initState() {
    super.initState();
    _futureLantai = CatalogService.fetchLantai();
  }

  Future<void> _muatUlang() async {
    final baru = CatalogService.fetchLantai();
    setState(() => _futureLantai = baru);
    try {
      await baru;
    } catch (_) {
      // error ditampilkan oleh FutureBuilder
    }
  }

  @override
  Widget build(BuildContext context) {
    final photoUrl = AuthService.instance.user?.photoUrl;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Billiard Reservation'),
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: CircleAvatar(
            backgroundColor: Colors.blueAccent,
            backgroundImage: photoUrl != null ? NetworkImage(photoUrl) : null,
            child: photoUrl == null ? const Icon(Icons.person, color: Colors.white) : null,
          ),
        ),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _muatUlang)],
      ),
      body: FutureBuilder<List<Lantai>>(
        future: _futureLantai,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _PesanError(pesan: '${snapshot.error}', onCoba: _muatUlang);
          }
          final data = snapshot.data ?? [];
          if (data.isEmpty) {
            return const Center(child: Text('Belum ada lantai yang aktif.'));
          }
          final lantai = data.firstWhere((l) => l.id == _lantaiId, orElse: () => data.first);
          final contoh = lantai.meja.isNotEmpty ? lantai.meja.first : null;

          return RefreshIndicator(
            onRefresh: _muatUlang,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                InputDecorator(
                  decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Pilih Lokasi'),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: lantai.id,
                      isExpanded: true,
                      items: data.map((l) => DropdownMenuItem(value: l.id, child: Text(l.nama))).toList(),
                      onChanged: (v) => setState(() => _lantaiId = v),
                    ),
                  ),
                ),
                if (lantai.deskripsi.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(lantai.deskripsi, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                ],
                if (contoh != null) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: Text('Spesifikasi Meja:\n${contoh.spesifikasiMeja}')),
                          Expanded(child: Text('Spesifikasi Stick:\n${contoh.spesifikasiStik}')),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (lantai.meja.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('Belum ada meja aktif di lantai ini.')),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: 1.2,
                    ),
                    itemCount: lantai.meja.length,
                    itemBuilder: (context, i) {
                      final meja = lantai.meja[i];
                      return GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => DetailReservasiPage(mejaData: meja, lantaiNama: lantai.nama),
                            ),
                          );
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade800),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Hero(
                                tag: 'ikon-meja-${meja.id}',
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                  decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(8)),
                                  child: const Icon(Icons.table_restaurant, color: Colors.white, size: 32),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(meja.nama, style: const TextStyle(fontWeight: FontWeight.bold)),
                              Text(meja.deskripsi, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                            ],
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

class _PesanError extends StatelessWidget {
  final String pesan;
  final VoidCallback onCoba;
  const _PesanError({required this.pesan, required this.onCoba});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(pesan, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onCoba, child: const Text('Coba Lagi')),
          ],
        ),
      ),
    );
  }
}
