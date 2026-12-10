import 'package:flutter/material.dart';
import 'package:midtrans_sdk/midtrans_sdk.dart';
import '../services/payment_service.dart';

class PembayaranPage extends StatefulWidget {
  final String namaMeja;
  final String jam;
  final String namaPemesan;
  final String metode;
  final String email;
  final String noWa;

  const PembayaranPage({
    super.key,
    required this.namaMeja,
    required this.jam,
    required this.namaPemesan,
    required this.metode,
    required this.email,
    required this.noWa,
  });

  @override
  State<PembayaranPage> createState() => _PembayaranPageState();
}

class _PembayaranPageState extends State<PembayaranPage> {
  static const int _total = 50000;

  MidtransSDK? _midtrans;
  String? _snapToken; // disimpan agar tidak membuat order_id ganda
  bool _loading = false;
  final String _orderId = 'BK-${DateTime.now().millisecondsSinceEpoch}';

  String _statusPembayaran = 'Menunggu Pembayaran';
  Color _warnaStatus = Colors.orange;

  @override
  void initState() {
    super.initState();
    _initMidtrans();
  }

  Future<void> _initMidtrans() async {
    try {
      _midtrans = await MidtransSDK.init(
        config: MidtransConfig(
          clientKey: PaymentService.clientKey,
          merchantBaseUrl: '${PaymentService.baseUrl}/',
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

  Future<void> _bayarOnline() async {
    setState(() => _loading = true);
    try {
      debugPrint('MIDTRANS: minta token ke ${PaymentService.baseUrl}');
      _snapToken ??= await PaymentService.buatSnapToken(
        orderId: _orderId,
        amount: _total,
        nama: widget.namaPemesan,
        email: widget.email,
        phone: widget.noWa,
        namaMeja: widget.namaMeja,
        jam: widget.jam,
      ).timeout(const Duration(seconds: 15));
      debugPrint('MIDTRANS: token diterima');

      if (_midtrans == null) {
        throw Exception('SDK Midtrans belum siap (init gagal)');
      }
      await _midtrans!.startPaymentUiFlow(token: _snapToken);
      debugPrint('MIDTRANS: startPaymentUiFlow dipanggil');
    } catch (e) {
      debugPrint('MIDTRANS ERROR: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _midtrans?.removeTransactionFinishedCallback();
    super.dispose();
  }

  void _onTransaksiSelesai(TransactionResult result) {
    final status = result.status.toLowerCase();
    debugPrint('Midtrans -> status: ${result.status}, '
        'message: ${result.message}, tipe: ${result.paymentType}');
    if (!mounted) return;

    final sukses = status.contains('success') ||
        status.contains('settlement') ||
        status.contains('capture');

    if (sukses) {
      setState(() {
        _statusPembayaran = 'LUNAS (Transaksi Berhasil)';
        _warnaStatus = Colors.green;
      });
    } else {
      // pending / dibatalkan / gagal: status tetap "Menunggu", user bisa coba lagi
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pembayaran belum selesai (${result.status})')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isOnline = widget.metode.contains('Online');

    return Scaffold(
      appBar: AppBar(title: const Text('Rincian Pembayaran')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Booking: ${widget.namaMeja}',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Order ID: $_orderId'),
            Text('Jam: ${widget.jam}'),
            Text('Nama: ${widget.namaPemesan}'),
            Text('Metode: ${widget.metode}'),
            const Divider(height: 32),
            const Text('Total Pembayaran:', style: TextStyle(fontSize: 16)),
            const Text('Rp 50.000',
                style: TextStyle(
                    fontSize: 32, fontWeight: FontWeight.bold, color: Colors.blueAccent)),
            const SizedBox(height: 16),
            AnimatedContainer(
              duration: const Duration(milliseconds: 500),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: _warnaStatus.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _warnaStatus),
              ),
              child: Text('Status: $_statusPembayaran',
                  style: TextStyle(color: _warnaStatus, fontWeight: FontWeight.bold)),
            ),
            const Spacer(),
            if (_statusPembayaran.contains('Menunggu')) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8)),
                child: Text(
                  isOnline
                      ? 'Klik tombol di bawah untuk membuka pembayaran Midtrans. Status akan otomatis berubah menjadi Lunas setelah berhasil.'
                      : 'Silakan lakukan pembayaran sebesar Rp 50.000 ke kasir di lokasi sebelum jam bermain dimulai.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.blueAccent),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: isOnline
                    ? (_loading ? null : _bayarOnline)
                    : () => Navigator.popUntil(context, ModalRoute.withName('/home')),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                  backgroundColor: isOnline ? Colors.green : Colors.grey,
                ),
                child: Text(
                  _loading
                      ? 'Memproses...'
                      : (isOnline ? 'Bayar Sekarang (Midtrans)' : 'Kembali ke Beranda'),
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
            ] else ...[
              ElevatedButton(
                onPressed: () => Navigator.popUntil(context, ModalRoute.withName('/home')),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                  backgroundColor: Colors.blueAccent,
                ),
                child: const Text('Selesai - Kembali ke Beranda',
                    style: TextStyle(color: Colors.white, fontSize: 16)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}