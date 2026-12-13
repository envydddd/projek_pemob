import 'package:flutter/material.dart';

import '../models/booking.dart';
import '../models/meja.dart';
import '../services/catalog_service.dart';
import '../utils/format.dart';
import '../widgets/date_bar.dart';
import '../widgets/slot_tile.dart';

/// Tamu hanya melihat jadwal; tidak bisa memilih slot atau melakukan reservasi.
class GuestDetailPage extends StatefulWidget {
  final Meja mejaData;
  final String lantaiNama;

  const GuestDetailPage({super.key, required this.mejaData, required this.lantaiNama});

  @override
  State<GuestDetailPage> createState() => _GuestDetailPageState();
}

class _GuestDetailPageState extends State<GuestDetailPage> {
  DateTime _tanggal = DateUtils.dateOnly(DateTime.now());
  late Future<List<Slot>> _future;

  @override
  void initState() {
    super.initState();
    _future = CatalogService.fetchSlots(widget.mejaData.id, _tanggal);
  }

  void _ganti(DateTime d) {
    setState(() {
      _tanggal = d;
      _future = CatalogService.fetchSlots(widget.mejaData.id, d);
    });
  }

  @override
  Widget build(BuildContext context) {
    final hariIni = DateUtils.dateOnly(DateTime.now());
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        elevation: 0,
        title: Text('Jadwal ${widget.mejaData.nama}', style: const TextStyle(color: Colors.white, fontSize: 16)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            height: 90,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(8)),
            child: Text(
              '${widget.lantaiNama} • ${widget.mejaData.nama}',
              style: const TextStyle(color: Colors.white, fontSize: 20),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text('${rupiah(widget.mejaData.hargaPerJam)} / jam', style: const TextStyle(color: Colors.white70)),
          ),
          const SizedBox(height: 16),
          DateBar(
            tanggal: _tanggal,
            firstDate: hariIni,
            lastDate: hariIni.add(const Duration(days: 30)),
            onChanged: _ganti,
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<Slot>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
              }
              if (snapshot.hasError) {
                return Text('${snapshot.error}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white));
              }
              return Column(children: (snapshot.data ?? []).map((s) => SlotTile(slot: s)).toList());
            },
          ),
          const SizedBox(height: 16),
          const Text(
            'Login terlebih dahulu untuk melakukan reservasi.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
