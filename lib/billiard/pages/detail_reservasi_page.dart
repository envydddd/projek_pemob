import 'package:flutter/material.dart';

import '../models/booking.dart';
import '../models/meja.dart';
import '../services/auth_service.dart';
import '../services/booking_service.dart';
import '../services/catalog_service.dart';
import '../services/graphql_api.dart';
import '../utils/format.dart';
import '../widgets/date_bar.dart';
import '../widgets/slot_tile.dart';
import 'pembayaran_page.dart';

class DetailReservasiPage extends StatefulWidget {
  final Meja mejaData;
  final String lantaiNama;

  const DetailReservasiPage({super.key, required this.mejaData, required this.lantaiNama});

  @override
  State<DetailReservasiPage> createState() => _DetailReservasiPageState();
}

class _DetailReservasiPageState extends State<DetailReservasiPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _namaController;
  late final TextEditingController _waController;

  DateTime _tanggal = DateUtils.dateOnly(DateTime.now());
  BookingRules? _rules;
  List<Slot> _slots = [];
  bool _memuatSlot = true;
  String? _errorSlot;

  int? _jamMulai;
  int _durasi = 1;
  String _metode = 'CASH'; // CASH | MIDTRANS
  bool _menyimpan = false;

  @override
  void initState() {
    super.initState();
    final user = AuthService.instance.user;
    _namaController = TextEditingController(text: user?.name ?? '');
    _waController = TextEditingController(text: user?.phone ?? '');
    _muatAwal();
  }

  @override
  void dispose() {
    _namaController.dispose();
    _waController.dispose();
    super.dispose();
  }

  Future<void> _muatAwal() async {
    try {
      _rules = await CatalogService.fetchRules();
    } catch (_) {
      // aturan bersifat pelengkap; jadwal tetap dicoba dimuat
    }
    await _muatSlot();
  }

  Future<void> _muatSlot() async {
    setState(() {
      _memuatSlot = true;
      _errorSlot = null;
    });
    try {
      final hasil = await CatalogService.fetchSlots(widget.mejaData.id, _tanggal);
      if (!mounted) return;
      setState(() {
        _slots = hasil;
        _memuatSlot = false;
        // pilihan lama dibatalkan jika jamnya sudah tidak tersedia
        if (_jamMulai != null && !_slots.any((s) => s.hour == _jamMulai && s.tersedia)) {
          _jamMulai = null;
          _durasi = 1;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorSlot = e.message;
        _memuatSlot = false;
      });
    }
  }

  /// Berapa jam berurutan yang masih kosong mulai dari jam terpilih (dibatasi aturan maksimum).
  int get _maksDurasi {
    if (_jamMulai == null) return 1;
    final batas = _rules?.maxDurationHours ?? 4;
    var jumlah = 0;
    for (var h = _jamMulai!; jumlah < batas; h++) {
      final slot = _slots.where((s) => s.hour == h).toList();
      if (slot.isEmpty || !slot.first.tersedia) break;
      jumlah++;
    }
    return jumlah < 1 ? 1 : jumlah;
  }

  Future<void> _prosesBooking() async {
    if (_jamMulai == null) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _menyimpan = true);
    try {
      final booking = await BookingService.createBooking(
        mejaId: widget.mejaData.id,
        tanggal: _tanggal,
        jamMulai: _jamMulai!,
        durasiJam: _durasi,
        metode: _metode,
        noWa: _waController.text.trim(),
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => PembayaranPage(booking: booking)),
      );
      if (!mounted) return;
      setState(() {
        _jamMulai = null;
        _durasi = 1;
      });
      _muatSlot(); // jadwal berubah setelah booking, muat ulang
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message), backgroundColor: Colors.red));
      _muatSlot();
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final meja = widget.mejaData;
    final hariIni = DateUtils.dateOnly(DateTime.now());
    final batasAkhir = hariIni.add(Duration(days: _rules?.maxDaysAhead ?? 30));
    final total = meja.hargaPerJam * _durasi;

    return Scaffold(
      appBar: AppBar(title: Text('Reservasi ${meja.nama}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Hero(
              tag: 'ikon-meja-${meja.id}',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 24),
                decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.table_restaurant, color: Colors.white, size: 64),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${widget.lantaiNama} • ${meja.nama}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  if (meja.deskripsi.isNotEmpty) Text(meja.deskripsi, style: const TextStyle(color: Colors.grey)),
                  const SizedBox(height: 8),
                  Text('Harga: ${rupiah(meja.hargaPerJam)} / jam', style: const TextStyle(color: Colors.blueAccent)),
                  if (meja.spesifikasiMeja.isNotEmpty || meja.spesifikasiStik.isNotEmpty) ...[
                    const Divider(height: 24),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text('Spesifikasi Meja:\n${meja.spesifikasiMeja}', style: const TextStyle(fontSize: 12))),
                        Expanded(child: Text('Spesifikasi Stick:\n${meja.spesifikasiStik}', style: const TextStyle(fontSize: 12))),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Pilih Tanggal & Jam Mulai', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          DateBar(
            tanggal: _tanggal,
            firstDate: hariIni,
            lastDate: batasAkhir,
            onChanged: (d) {
              setState(() {
                _tanggal = d;
                _jamMulai = null;
                _durasi = 1;
              });
              _muatSlot();
            },
          ),
          const SizedBox(height: 12),
          if (_memuatSlot)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (_errorSlot != null)
            Column(
              children: [
                Text(_errorSlot!, textAlign: TextAlign.center),
                TextButton(onPressed: _muatSlot, child: const Text('Coba Lagi')),
              ],
            )
          else
            ..._slots.map(
              (s) => SlotTile(
                slot: s,
                dipilih: _jamMulai == s.hour,
                onTap: () => setState(() {
                  _jamMulai = s.hour;
                  _durasi = 1;
                }),
              ),
            ),
          if (_jamMulai != null) ...[
            const SizedBox(height: 16),
            const Text('Durasi Bermain', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (var d = 1; d <= _maksDurasi; d++)
                  ChoiceChip(
                    label: Text('$d jam'),
                    selected: _durasi == d,
                    onSelected: (_) => setState(() => _durasi = d),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            const Text('Lengkapi Data Booking', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _namaController,
                    decoration: const InputDecoration(labelText: 'Nama Pemesan', border: OutlineInputBorder()),
                    readOnly: true,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _waController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Nomor WhatsApp', border: OutlineInputBorder()),
                    validator: (v) {
                      final angka = (v ?? '').replaceAll(RegExp(r'[\s\-()]'), '');
                      if (angka.isEmpty) return 'Nomor WA wajib diisi';
                      if (!RegExp(r'^\+?\d{8,15}$').hasMatch(angka)) return 'Nomor WA tidak valid (8-15 digit)';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'CASH', label: Text('Cash / Offline'), icon: Icon(Icons.payments_outlined)),
                        ButtonSegment(value: 'MIDTRANS', label: Text('Online (Midtrans)'), icon: Icon(Icons.credit_card)),
                      ],
                      selected: {_metode},
                      onSelectionChanged: (s) => setState(() => _metode = s.first),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${_jamMulai.toString().padLeft(2, '0')}:00 • $_durasi jam'),
                      Text(rupiah(total),
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.blueAccent)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _menyimpan ? null : _prosesBooking,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                      backgroundColor: Colors.blueAccent,
                    ),
                    child: Text(_menyimpan ? 'Memproses...' : 'Booking Slot Ini',
                        style: const TextStyle(color: Colors.white, fontSize: 16)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
