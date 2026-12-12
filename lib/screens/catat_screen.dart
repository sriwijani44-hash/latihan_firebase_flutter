import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../data.dart';
import 'app_header.dart';

class CatatScreen extends StatefulWidget {
  const CatatScreen({super.key});

  @override
  State<CatatScreen> createState() => _CatatScreenState();
}

class _CatatScreenState extends State<CatatScreen> {
  final Map<String, int> _qty = {};
  bool _saving = false;

  Future<void> _simpan(List<ItemMenu> menu) async {
    setState(() => _saving = true);
    try {
      final waktu = Timestamp.now();
      final batch = FirebaseFirestore.instance.batch();
      for (final m in menu) {
        final q = _qty[m.id] ?? 0;
        if (q <= 0) continue;
        batch.set(penjualanRef().doc(), {
          'menuId': m.id,
          'nama': m.nama,
          'harga': m.harga,
          'jumlah': q,
          'total': m.harga * q,
          'waktu': waktu,
        });
        // Stok berkurang otomatis sesuai jumlah yang terjual.
        if (m.stok != null) {
          batch.update(
              menuRef().doc(m.id), {'stok': FieldValue.increment(-q)});
        }
      }
      await batch.commit();
      if (!mounted) return;
      setState(() => _qty.clear());
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(
          content: Text(
              'Tersimpan: stok berkurang & uang masuk bertambah otomatis')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal menyimpan: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _tombol(IconData ikon, VoidCallback? onTap, {required bool isi}) {
    return Material(
      color: isi ? teal : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: isi ? null : Border.all(color: const Color(0xFFE2D0B4)),
          ),
          child: Icon(ikon,
              color: onTap == null
                  ? Colors.black26
                  : (isi ? Colors.white : ink)),
        ),
      ),
    );
  }

  Widget _kartu(ItemMenu m) {
    final q = _qty[m.id] ?? 0;
    final habis = m.stok != null && m.stok! <= 0;
    final batas = m.stok != null && q >= m.stok!;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: q > 0 ? const Color(0xFFFFF4D6) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEFE3CE)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              fotoMenu(m.foto, size: 60),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.nama,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(rupiah(m.harga),
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: chili)),
                    if (m.stok != null)
                      Text(
                          habis
                              ? 'Habis'
                              : (m.stok! <= 3
                                  ? 'Stok menipis: ${m.stok! - q}'
                                  : 'Stok: ${m.stok! - q}'),
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: habis
                                  ? chili
                                  : (m.stok! <= 3
                                      ? const Color(0xFFB7791F)
                                      : Colors.black54))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('Jumlah terjual',
                  style: TextStyle(fontSize: 13, color: Colors.black54)),
              const Spacer(),
              _tombol(Icons.remove,
                  q == 0 ? null : () => setState(() => _qty[m.id] = q - 1),
                  isi: false),
              SizedBox(
                width: 40,
                child: Text('$q',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              _tombol(
                  Icons.add,
                  (habis || batas)
                      ? null
                      : () => setState(() => _qty[m.id] = q + 1),
                  isi: true),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: menuRef().orderBy('nama').snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Gagal memuat menu: ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final menu = snap.data!.docs.map(ItemMenu.fromDoc).toList();
          final baris = kelompokkanMenu(menu);
          final total =
              menu.fold<int>(0, (s, m) => s + m.harga * (_qty[m.id] ?? 0));
          final porsi = menu.fold<int>(0, (s, m) => s + (_qty[m.id] ?? 0));

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  children: [
                    const AppHeader(),
                    const SizedBox(height: 20),
                    const Text('Catat Penjualan',
                        style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: ink)),
                    const SizedBox(height: 2),
                    const Text('Laku berapa hari ini? Yuk, catat!',
                        style: TextStyle(fontSize: 14, color: Colors.black54)),
                    const SizedBox(height: 10),
                    // Uang masuk hari ini: naik otomatis setelah Simpan.
                    StreamBuilder<List<Sale>>(
                      stream: salesStream(1),
                      builder: (context, s) {
                        final masuk = (s.data ?? const <Sale>[])
                            .fold<int>(0, (a, b) => a + b.total);
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCEDE9),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.payments_outlined, color: teal),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text('Uang masuk hari ini',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700)),
                              ),
                              Text(rupiah(masuk),
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: teal)),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    if (menu.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Text('Belum ada menu. Tambah dulu di tab Menu.',
                            textAlign: TextAlign.center),
                      ),
                    for (final b in baris)
                      if (b is String) judulKategori(b) else _kartu(b as ItemMenu),
                  ],
                ),
              ),
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Total penjualan',
                                  style: TextStyle(fontWeight: FontWeight.w700)),
                              Text('$porsi porsi / gelas',
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.black54)),
                            ],
                          ),
                        ),
                        Text(rupiah(total),
                            style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: chili)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: chili,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14))),
                        onPressed:
                            (total == 0 || _saving) ? null : () => _simpan(menu),
                        icon: const Icon(Icons.check),
                        label: Text(_saving ? 'Menyimpan...' : 'Simpan',
                            style: const TextStyle(fontSize: 18)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text('Catatan tersimpan di akun Anda.',
                        style: TextStyle(fontSize: 11, color: Colors.black45)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
