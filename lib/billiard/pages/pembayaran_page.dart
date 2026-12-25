import 'package:flutter/material.dart';
import 'package:midtrans_sdk/midtrans_sdk.dart';

import '../config/api_config.dart';
import '../models/booking.dart';
import '../services/booking_service.dart';
import '../services/graphql_api.dart';
import '../services/payment_service.dart';
import '../utils/format.dart';

/// Rincian reservasi + pembayaran. Dipakai setelah booking dibuat DAN saat membuka item dari Riwayat.
/// Status pembayaran selalu berasal dari backend (webhook Midtrans / pengecekan resmi), bukan dari aplikasi.
class PembayaranPage extends StatefulWidget {
  final Booking booking;
  const PembayaranPage({super.key, required this.booking});

  @override
  State<PembayaranPage> createState() => _PembayaranPageState();
}

class _PembayaranPageState extends State<PembayaranPage> {
  late Booking _booking;
  MidtransSDK? _midtrans;
  bool _sibuk = false;

  @override
  void initState() {
    super.initState();
    _booking = widget.booking;
    if (_booking.perluBayarOnline) _initMidtrans();
  }

  Future<void> _initMidtrans() async {
    try {
      final cfg = await PaymentService.fetchConfig();
      _midtrans = await MidtransSDK.init(
        config: MidtransConfig(
          clientKey: cfg.clientKey,
          merchantBaseUrl: '${ApiConfig.baseUrl}/',
          colorTheme: ColorTheme(
            colorPrimary: Colors.blueAccent,
            colorPrimaryDark: Colors.blueAccent,
            colorSecondary: Colors.blueAccent,
          ),
          enableLog: true,
        ),
      );
      _midtrans!.setTransactionFinishedCallback(_onTransaksiSelesai);
      debugPrint('MIDTRANS: SDK siap');
    } catch (e) {
      debugPrint('MIDTRANS INIT ERROR: $e');
    }
  }

  @override
  void dispose() {
    _midtrans?.removeTransactionFinishedCallback();
    super.dispose();
  }

  void _snack(String pesan, {Color warna = Colors.black87}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan), backgroundColor: warna));
  }

  /// Dipanggil SDK saat layar Midtrans ditutup. Hasilnya TIDAK dipercaya:
  /// aplikasi hanya meminta backend memeriksa status resmi ke Midtrans.
  void _onTransaksiSelesai(TransactionResult result) {
    debugPrint('Midtrans -> status: ${result.status}, message: ${result.message}');
    _sinkronkanDenganUlang();
  }

  /// Midtrans kadang butuh beberapa detik sebelum status "settlement" tersedia,
  /// jadi pengecekan diulang sampai 4 kali (jeda 3 detik).
  Future<void> _sinkronkanDenganUlang() async {
    for (var i = 0; i < 4; i++) {
      await _sinkronkan(tampilPesan: false);
      if (!mounted || !_booking.menunggu) break;
      await Future.delayed(const Duration(seconds: 3));
    }
    if (!mounted) return;
    if (_booking.lunas) {
      _snack('Pembayaran berhasil. Reservasi LUNAS.', warna: Colors.green);
    } else if (_booking.menunggu) {
      _snack('Pembayaran belum terverifikasi server. Tekan Cek Status Pembayaran sebentar lagi.');
    } else {
      _snack('Status: ${_booking.statusLabel}', warna: Colors.orange);
    }
  }

  Future<void> _sinkronkan({bool tampilPesan = true}) async {
    if (!mounted) return;
    setState(() => _sibuk = true);
    try {
      final baru = await BookingService.syncPayment(_booking.id);
      if (!mounted) return;
      setState(() => _booking = baru);
      if (tampilPesan) {
        if (baru.lunas) {
          _snack('Pembayaran berhasil. Reservasi LUNAS.', warna: Colors.green);
        } else if (baru.menunggu) {
          _snack('Pembayaran belum diterima. Selesaikan pembayaran lalu cek status lagi.');
        } else {
          _snack('Status: ${baru.statusLabel}', warna: Colors.orange);
        }
      }
    } on ApiException catch (e) {
      _snack(e.message, warna: Colors.red);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _bayarOnline() async {
    setState(() => _sibuk = true);
    try {
      var token = _booking.payment?.snapToken;
      if (token == null) {
        final segar = await BookingService.getBooking(_booking.id);
        if (mounted) setState(() => _booking = segar);
        token = segar.payment?.snapToken;
      }
      if (token == null) {
        _snack('Token pembayaran tidak tersedia. Reservasi mungkin sudah kedaluwarsa.', warna: Colors.red);
        return;
      }
      if (_midtrans == null) {
        await _initMidtrans();
      }
      if (_midtrans == null) {
        _snack('SDK Midtrans belum siap. Coba lagi.', warna: Colors.red);
        return;
      }
      await _midtrans!.startPaymentUiFlow(token: token);
    } on ApiException catch (e) {
      _snack(e.message, warna: Colors.red);
    } catch (e) {
      debugPrint('MIDTRANS ERROR: $e');
      _snack('Gagal membuka pembayaran: $e', warna: Colors.red);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _batalkan() async {
    final yakin = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Batalkan Reservasi?'),
        content: const Text('Jadwal akan dibebaskan dan reservasi ini tidak dapat dipulihkan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Tidak')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Ya, Batalkan')),
        ],
      ),
    );
    if (yakin != true) return;
    setState(() => _sibuk = true);
    try {
      final baru = await BookingService.cancelBooking(_booking.id);
      if (!mounted) return;
      setState(() => _booking = baru);
      _snack('Reservasi dibatalkan.', warna: Colors.orange);
    } on ApiException catch (e) {
      _snack(e.message, warna: Colors.red);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  void _keBeranda() => Navigator.popUntil(context, (route) => route.isFirst);

  @override
  Widget build(BuildContext context) {
    final b = _booking;
    final warna = warnaStatus(b.status);
    final metodeLabel = (b.payment?.isMidtrans ?? false) ? 'Online (Midtrans)' : 'Cash / Offline';

    return Scaffold(
      appBar: AppBar(title: const Text('Rincian Reservasi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${b.meja.nama} • ${b.floorName}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('Kode: ${b.code}'),
          Text('Tanggal: ${tanggalPanjang(b.startAt)}'),
          Text('Jam: ${jamMenit(b.startAt)} - ${jamMenit(b.endAt)} (${b.durationHours} jam)'),
          Text('Nama: ${b.customerName}'),
          Text('WhatsApp: ${b.customerPhone}'),
          Text('Metode: $metodeLabel'),
          const Divider(height: 32),
          const Text('Total Pembayaran:', style: TextStyle(fontSize: 16)),
          Text(rupiah(b.totalAmount),
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.blueAccent)),
          const SizedBox(height: 16),
          AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: warna.withOpacity(0.2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: warna),
            ),
            child: Text('Status: ${b.statusLabel}', style: TextStyle(color: warna, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 24),
          if (b.perluBayarOnline) ...[
            _Info(
              'Klik tombol di bawah untuk membuka pembayaran Midtrans. '
              '${b.expiresAt != null ? 'Selesaikan sebelum ${jamMenit(b.expiresAt!)}. ' : ''}'
              'Status akan menjadi LUNAS setelah pembayaran terverifikasi server.',
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _sibuk ? null : _bayarOnline,
              style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50), backgroundColor: Colors.green),
              child: Text(_sibuk ? 'Memproses...' : 'Bayar Sekarang (Midtrans)',
                  style: const TextStyle(color: Colors.white, fontSize: 16)),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _sibuk ? null : () => _sinkronkan(),
              style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
              child: const Text('Cek Status Pembayaran'),
            ),
          ] else if (b.menunggu) ...[
            _Info('Bayar ${rupiah(b.totalAmount)} di kasir sebelum jam bermain dimulai. '
                'Admin akan menandai reservasi ini LUNAS setelah pembayaran diterima.'),
          ] else if (b.lunas) ...[
            const _Info('Pembayaran diterima. Tunjukkan kode reservasi ini saat datang.'),
          ] else ...[
            const _Info('Reservasi ini sudah tidak aktif.'),
          ],
          if (b.canCancel) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: _sibuk ? null : _batalkan,
              child: const Text('Batalkan Reservasi', style: TextStyle(color: Colors.redAccent)),
            ),
          ],
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _keBeranda,
            style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50), backgroundColor: Colors.blueAccent),
            child: const Text('Kembali ke Beranda', style: TextStyle(color: Colors.white, fontSize: 16)),
          ),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  final String teks;
  const _Info(this.teks);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.blue.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
      child: Text(teks, textAlign: TextAlign.center, style: const TextStyle(color: Colors.blueAccent)),
    );
  }
}
