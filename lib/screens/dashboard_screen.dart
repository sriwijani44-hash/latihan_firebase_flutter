import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../data.dart';
import 'app_header.dart';

/// Set false sebelum presentasi/kumpul supaya tombol hapus tidak terlihat.
/// Ubah ke true hanya saat ingin mengosongkan data uji.
const kTampilkanTombolHapus = false;

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _bulan = false; // false = 7 hari, true = 1 bulan (30 hari)
  bool _busy = false;
  bool _semuaTerjual = false; // true = tampilkan semua menu terjual
  static const _hari = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

  Future<void> _hapus() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus semua catatan penjualan?'),
        content: const Text(
          'Semua catatan penjualan akan dihapus dan Dashboard kembali '
          'kosong. Menu tidak ikut terhapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: chili),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final n = await hapusSemuaPenjualan();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$n catatan penjualan dihapus')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _singkat(int v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}jt';
    if (v >= 1000) return '${(v / 1000).round()}rb';
    return '$v';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Sale>>(
      stream: salesStream(30),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Gagal memuat data: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final n = _bulan ? 28 : 7;

        int selisih(Sale s) => today
            .difference(DateTime(s.waktu.year, s.waktu.month, s.waktu.day))
            .inDays;

        // Penjualan pada periode terpilih (7 atau 30 hari terakhir).
        final sales = snap.data!
            .where((s) => selisih(s) >= 0 && selisih(s) < n)
            .toList();

        // Batang grafik: 7 hari = per hari; 1 bulan = 6 batang @5 hari.
        final jumlahBatang = _bulan ? 4 : 7;
        final nilai = List<int>.filled(jumlahBatang, 0);
        for (final s in sales) {
          final diff = selisih(s);
          final idx = _bulan ? 3 - (diff ~/ 7) : 6 - diff;
          nilai[idx] += s.total;
        }
        final label = List.generate(jumlahBatang, (i) {
          if (!_bulan) {
            return _hari[today.subtract(Duration(days: 6 - i)).weekday - 1];
          }
          final d = today.subtract(Duration(days: 27 - i * 7));
          final e = d.add(const Duration(days: 6));
          return 'Minggu ${i + 1}\n${d.day}/${d.month}–${e.day}/${e.month}';
        });

        final omzet = sales.fold<int>(0, (a, b) => a + b.total);
        final hariIni = sales
            .where((s) => selisih(s) == 0)
            .fold<int>(0, (a, b) => a + b.total);
        final maxNilai = max(1, nilai.reduce(max));
        final top = topMenus(sales);
        final jam = jamRamai(sales);
        final periode = _bulan ? '4 minggu terakhir' : '7 hari terakhir';

        return SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              const AppHeader(),
              const SizedBox(height: 20),
              const Text(
                'Dashboard',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Lihat usaha Anda tumbuh, setiap hari.',
                style: TextStyle(fontSize: 14, color: Colors.black54),
              ),
              const SizedBox(height: 14),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('7 hari')),
                  ButtonSegment(value: true, label: Text('4 minggu')),
                ],
                selected: {_bulan},
                onSelectionChanged: (s) => setState(() => _bulan = s.first),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: teal,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Omzet $periode',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      rupiah(omzet),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Hari ini: ${rupiah(hariIni)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Sedikit demi sedikit, jadi bukit.',
                      style: TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFEFE3CE)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _bulan ? 'Omzet 4 minggu' : 'Omzet 7 hari',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _bulan
                          ? 'Per minggu (7 hari), tanggal awal–akhir di bawah batang'
                          : 'Per hari, dari catatan penjualan Anda',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 170,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: List.generate(jumlahBatang, (i) {
                          final terakhir = i == jumlahBatang - 1;
                          return Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  _singkat(nilai[i]),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  height: max(4.0, 110 * nilai[i] / maxNilai),
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: terakhir
                                        ? chili
                                        : const Color(0xFFA9CBB7),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  label[i],
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: _bulan ? 10 : 12,
                                    color: Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _denganSatuan(
                (satuan) => _rincianTerjual(sales, periode, satuan),
              ),
              const SizedBox(height: 14),
              _denganSatuan(
                (satuan) => _info(
                  Icons.restaurant_menu,
                  const Color(0xFFFBE3B0),
                  'Menu terlaris ($periode)',
                  top.isEmpty ? 'Belum ada penjualan' : top.first.nama,
                  top.isEmpty
                      ? null
                      : '${top.first.jumlah} ${satuan(top.first.nama)} terjual',
                ),
              ),
              const SizedBox(height: 12),
              _info(
                Icons.bar_chart,
                const Color(0xFFDCEDE9),
                'Jam ramai',
                jam,
                sales.isEmpty ? null : 'Jam dengan penjualan terbanyak',
              ),
              const SizedBox(height: 12),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: menuRef().snapshots(),
                builder: (context, ms) {
                  final menus = ms.hasData
                      ? ms.data!.docs.map(ItemMenu.fromDoc).toList()
                      : <ItemMenu>[];
                  final tipis =
                      menus
                          .where((m) => m.stok != null && m.stok! <= 3)
                          .toList()
                        ..sort((a, b) => a.stok!.compareTo(b.stok!));
                  return _info(
                    Icons.inventory_2_outlined,
                    const Color(0xFFF6D5CB),
                    'Stok menipis / habis',
                    tipis.isEmpty
                        ? 'Semua stok aman'
                        : tipis.take(2).map((m) => m.nama).join(', '),
                    tipis.isEmpty
                        ? 'Stok berkurang otomatis saat Simpan'
                        : '${tipis.length} menu perlu diisi ulang',
                  );
                },
              ),
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  'Semua angka dihitung dari catatan di tab Catat.',
                  style: TextStyle(fontSize: 11, color: Colors.black45),
                ),
              ),
              const SizedBox(height: 10),
              if (kTampilkanTombolHapus)
                TextButton.icon(
                  onPressed: _busy ? null : _hapus,
                  icon: const Icon(Icons.delete_sweep_outlined, color: chili),
                  label: const Text(
                    'Hapus semua catatan penjualan',
                    style: TextStyle(color: chili),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Satuan per menu: Minuman = "gelas", selain itu "porsi".
  Widget _denganSatuan(Widget Function(String Function(String nama)) bangun) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: menuRef().snapshots(),
      builder: (context, ms) {
        final kat = <String, String>{};
        if (ms.hasData) {
          for (final m in ms.data!.docs.map(ItemMenu.fromDoc)) {
            kat[m.nama] = m.kategori;
          }
        }
        return bangun((nama) => kat[nama] == 'Minuman' ? 'gelas' : 'porsi');
      },
    );
  }

  /// Daftar menu yang terjual pada periode terpilih (dari catatan di tab Catat).
  Widget _rincianTerjual(
    List<Sale> sales,
    String periode,
    String Function(String) satuan,
  ) {
    final porsi = <String, int>{};
    final uang = <String, int>{};
    for (final s in sales) {
      porsi[s.nama] = (porsi[s.nama] ?? 0) + s.jumlah;
      uang[s.nama] = (uang[s.nama] ?? 0) + s.total;
    }
    final daftar = porsi.keys.toList()
      ..sort((a, b) => porsi[b]!.compareTo(porsi[a]!));
    const maks = 6;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFEFE3CE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Menu yang terjual',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            periode,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 10),
          if (daftar.isEmpty)
            const Text(
              'Belum ada penjualan',
              style: TextStyle(color: Colors.black54),
            )
          else ...[
            for (final n in (_semuaTerjual ? daftar : daftar.take(maks)))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        n,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '${porsi[n]} ${satuan(n)}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 84,
                      child: Text(
                        rupiah(uang[n]!),
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: teal,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (daftar.length > maks)
              InkWell(
                onTap: () => setState(() => _semuaTerjual = !_semuaTerjual),
                child: Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 2),
                  child: Text(
                    _semuaTerjual
                        ? 'Tampilkan lebih sedikit'
                        : 'Lihat semua (+${daftar.length - maks} menu lainnya)',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: teal,
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _info(
    IconData ikon,
    Color warna,
    String judul,
    String nilai,
    String? sub,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEFE3CE)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: warna,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(ikon, color: ink),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
                Text(
                  nilai,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (sub != null)
                  Text(
                    sub,
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
