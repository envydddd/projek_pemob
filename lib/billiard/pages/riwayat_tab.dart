import 'package:flutter/material.dart';

import '../models/booking.dart';
import '../services/booking_service.dart';
import '../utils/format.dart';
import 'pembayaran_page.dart';

class RiwayatTab extends StatefulWidget {
  const RiwayatTab({super.key});

  @override
  State<RiwayatTab> createState() => _RiwayatTabState();
}

class _RiwayatTabState extends State<RiwayatTab> {
  late Future<List<Booking>> _future;

  @override
  void initState() {
    super.initState();
    _future = BookingService.myBookings();
    BookingEvents.changed.addListener(_onReservasiBerubah);
  }

  @override
  void dispose() {
    BookingEvents.changed.removeListener(_onReservasiBerubah);
    super.dispose();
  }

  /// Dipanggil otomatis setiap ada reservasi baru/dibatalkan/berubah status pembayarannya.
  void _onReservasiBerubah() {
    if (mounted) _muatUlang();
  }

  Future<void> _muatUlang() async {
    final baru = BookingService.myBookings();
    setState(() => _future = baru);
    try {
      await baru;
    } catch (_) {
      // error ditampilkan oleh FutureBuilder
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Reservasi Saya'),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _muatUlang)],
      ),
      body: FutureBuilder<List<Booking>>(
        future: _future,
        builder: (context, snapshot) {
          // Data lama tetap tampil saat memuat ulang, jadi layar tidak berkedip
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError && !snapshot.hasData) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${snapshot.error}', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: _muatUlang, child: const Text('Coba Lagi')),
                  ],
                ),
              ),
            );
          }
          final data = snapshot.data ?? [];
          if (data.isEmpty) {
            return const Center(child: Text('Belum ada reservasi.'));
          }
          return RefreshIndicator(
            onRefresh: _muatUlang,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: data.length,
              itemBuilder: (context, index) {
                final item = data[index];
                return Card(
                  color: const Color(0xFF1E293B),
                  margin: const EdgeInsets.only(bottom: 16),
                  child: ListTile(
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => PembayaranPage(booking: item)),
                      );
                      _muatUlang(); // status bisa berubah setelah membuka rincian
                    },
                    leading: const CircleAvatar(
                      backgroundColor: Colors.blueAccent,
                      child: Icon(Icons.receipt_long, color: Colors.white),
                    ),
                    title: Text(
                      '${item.meja.nama} (${tanggalSingkat(item.startAt)})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      'ID: ${item.code}\nJam: ${jamMenit(item.startAt)} - ${jamMenit(item.endAt)}',
                    ),
                    isThreeLine: true,
                    trailing: Chip(
                      label: Text(
                        item.statusLabel,
                        style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                      backgroundColor: warnaStatus(item.status),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
