import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

// ====== Warna (sama dengan desain presentasi) ======
const cream = Color(0xFFFBF4E8);
const sand = Color(0xFFF3E6D0);
const ink = Color(0xFF2A1B12);
const chili = Color(0xFFC2411F);
const teal = Color(0xFF1B6F63);
const sun = Color(0xFFF2B134);

// Nama model AI. Jika muncul error 404 / model tidak ditemukan, cek daftar
// model terbaru di https://firebase.google.com/docs/ai-logic/models lalu ganti di sini.
const kModelAI = 'gemini-3.8-flash';

// Kunci API Gemini dari https://aistudio.google.com/apikey
// Diisi supaya AI jalan tanpa Firebase App Check. JANGAN dibagikan/di-upload.
// Jika dikosongkan, aplikasi mencoba jalur Firebase AI Logic.
const kGeminiKey = '';

// Kunci API Groq dari https://console.groq.com/keys (gratis, cepat).
// Jika diisi, Groq dicoba lebih dulu. JANGAN dibagikan/di-upload.
const kGroqKey = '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';

// Model cadangan jika model utama sedang sibuk (error 503) atau tidak ditemukan.
const kModelCadangan = ['gemini-flash-latest', 'gemini-3.8-flash-lite'];

/// 15000 -> "Rp15.000"
String rupiah(num v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return 'Rp$b';
}

String _dua(int n) => n.toString().padLeft(2, '0');

// ====== Referensi Firestore: users/{uid}/menu dan users/{uid}/penjualan ======
DocumentReference<Map<String, dynamic>> _userDoc() => FirebaseFirestore.instance
    .collection('users')
    .doc(FirebaseAuth.instance.currentUser!.uid);

CollectionReference<Map<String, dynamic>> menuRef() =>
    _userDoc().collection('menu');

/// Profil pemilik: users/{uid}/profil/data
DocumentReference<Map<String, dynamic>> profilRef() =>
    _userDoc().collection('profil').doc('data');

CollectionReference<Map<String, dynamic>> penjualanRef() =>
    _userDoc().collection('penjualan');

// ====== Model data ======
class ItemMenu {
  final String id;
  final String nama;
  final int harga;
  final String kategori;
  final String deskripsi;
  final String foto; // base64, kosong jika tidak ada foto
  final int? stok; // null = stok belum diatur

  ItemMenu(
    this.id,
    this.nama,
    this.harga,
    this.kategori, [
    this.deskripsi = '',
    this.foto = '',
    this.stok,
  ]);

  factory ItemMenu.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data();
    return ItemMenu(
      d.id,
      (m['nama'] ?? '') as String,
      ((m['harga'] ?? 0) as num).toInt(),
      (m['kategori'] ?? 'Makanan') as String,
      (m['deskripsi'] ?? '') as String,
      (m['foto'] ?? '') as String,
      m['stok'] == null ? null : (m['stok'] as num).toInt(),
    );
  }
}

const urutanKategori = ['Makanan', 'Minuman', 'Snack'];

/// Urut per kategori (Makanan, Minuman, Snack), lalu abjad A-Z.
/// Hasil berupa daftar: judul kategori (String) diselingi ItemMenu.
List<Object> kelompokkanMenu(List<ItemMenu> menu) {
  int cmp(ItemMenu a, ItemMenu b) =>
      a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
  final hasil = <Object>[];
  for (final k in urutanKategori) {
    final isi = menu.where((m) => m.kategori == k).toList()..sort(cmp);
    if (isi.isEmpty) continue;
    hasil.add(k);
    hasil.addAll(isi);
  }
  final lain = menu.where((m) => !urutanKategori.contains(m.kategori)).toList()
    ..sort(cmp);
  if (lain.isNotEmpty) {
    hasil.add('Lainnya');
    hasil.addAll(lain);
  }
  return hasil;
}

Widget judulKategori(String k) => Padding(
  padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
  child: Text(
    k.toUpperCase(),
    style: const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.5,
      color: chili,
    ),
  ),
);

/// Foto kecil menu (dari teks base64). Jika kosong, tampil ikon makanan.
Widget fotoMenu(String b64, {double size = 56}) {
  Widget kotak(Widget isi) => ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: SizedBox(width: size, height: size, child: isi),
  );
  final placeholder = Container(
    color: const Color(0xFFE2D0B4),
    child: Icon(Icons.restaurant, color: ink, size: size * 0.5),
  );
  if (b64.isEmpty) return kotak(placeholder);
  try {
    return kotak(
      Image.memory(
        base64Decode(b64),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => placeholder,
      ),
    );
  } catch (_) {
    return kotak(placeholder);
  }
}

class Sale {
  final String nama;
  final int harga;
  final int jumlah;
  final int total;
  final DateTime waktu;

  Sale(this.nama, this.harga, this.jumlah, this.total, this.waktu);

  factory Sale.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data();
    return Sale(
      (m['nama'] ?? '') as String,
      ((m['harga'] ?? 0) as num).toInt(),
      ((m['jumlah'] ?? 0) as num).toInt(),
      ((m['total'] ?? 0) as num).toInt(),
      ((m['waktu'] as Timestamp?) ?? Timestamp.now()).toDate(),
    );
  }
}

class TopMenu {
  final String nama;
  final int jumlah;
  final int harga;
  TopMenu(this.nama, this.jumlah, this.harga);
}

// ====== Pengambilan data penjualan N hari terakhir (termasuk hari ini) ======
DateTime _awalHari(int days) {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day).subtract(Duration(days: days - 1));
}

Stream<List<Sale>> salesStream(int days) {
  return penjualanRef()
      .where(
        'waktu',
        isGreaterThanOrEqualTo: Timestamp.fromDate(_awalHari(days)),
      )
      .snapshots()
      .map((s) => s.docs.map(Sale.fromDoc).toList());
}

Future<List<Sale>> fetchSales(int days) async {
  final snap = await penjualanRef()
      .where(
        'waktu',
        isGreaterThanOrEqualTo: Timestamp.fromDate(_awalHari(days)),
      )
      .get();
  return snap.docs.map(Sale.fromDoc).toList();
}

// ====== Analisis sederhana (tanpa AI) ======
List<TopMenu> topMenus(List<Sale> sales, {int limit = 3}) {
  final qty = <String, int>{};
  final price = <String, int>{};
  for (final s in sales) {
    qty[s.nama] = (qty[s.nama] ?? 0) + s.jumlah;
    price[s.nama] = s.harga;
  }
  final list =
      qty.entries
          .map((e) => TopMenu(e.key, e.value, price[e.key] ?? 0))
          .toList()
        ..sort((a, b) => b.jumlah.compareTo(a.jumlah));
  return list.take(limit).toList();
}

String jamRamai(List<Sale> sales) {
  if (sales.isEmpty) return '-';
  final perJam = List<int>.filled(24, 0);
  for (final s in sales) {
    perJam[s.waktu.hour] += s.jumlah;
  }
  var best = 0;
  for (var i = 1; i < 24; i++) {
    if (perJam[i] > perJam[best]) best = i;
  }
  return '${_dua(best)}.00–${_dua((best + 1) % 24)}.00';
}

/// Hapus SEMUA catatan penjualan (untuk mengosongkan data contoh sebelum demo).
Future<int> hapusSemuaPenjualan() async {
  final db = FirebaseFirestore.instance;
  var total = 0;
  while (true) {
    final snap = await penjualanRef().limit(400).get();
    if (snap.docs.isEmpty) break;
    final batch = db.batch();
    for (final doc in snap.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
    total += snap.docs.length;
  }
  return total;
}
