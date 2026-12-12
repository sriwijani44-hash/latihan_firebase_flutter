import 'dart:convert';
import 'dart:math';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:http/http.dart' as http;

import '../data.dart';
import 'app_header.dart';

// Ubah ke false sebelum presentasi supaya pesan teknis tidak tampil.
const kTampilkanDetailError = true;

class PromoScreen extends StatefulWidget {
  const PromoScreen({super.key});

  @override
  State<PromoScreen> createState() => _PromoScreenState();
}

class _PromoScreenState extends State<PromoScreen> {
  final _rnd = Random();
  String _platform = 'Instagram';
  String? _hasil;
  String? _error;
  bool _fallback = false;
  bool _loading = false;
  ItemMenu? _a;
  ItemMenu? _b;
  int _normal = 0;
  int _harga = 0;

  static List<String>? _daftarGroq;

  /// Minta daftar model Groq yang BENAR-BENAR tersedia untuk kunci ini.
  Future<List<String>> _modelGroq() async {
    if (_daftarGroq != null) return _daftarGroq!;
    final res = await http.get(
      Uri.parse('https://api.groq.com/openai/v1/models'),
      headers: {'Authorization': 'Bearer $kGroqKey'},
    ).timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      throw 'Daftar model Groq ${res.statusCode}';
    }
    final j = jsonDecode(utf8.decode(res.bodyBytes));
    final nama = <String>[];
    for (final m in (j['data'] as List)) {
      final id = m['id'] as String;
      if (RegExp(r'whisper|guard|tts|orpheus|safeguard|compound|allam|embed|distil')
          .hasMatch(id)) {
        continue;
      }
      nama.add(id);
    }
    int skor(String n) {
      if (n.contains('llama-3.3')) return 0;
      if (n.contains('llama')) return 1;
      if (n.contains('gpt-oss')) return 3;
      return 2;
    }

    nama.sort((x, y) {
      final c = skor(x).compareTo(skor(y));
      return c != 0 ? c : x.compareTo(y);
    });
    _daftarGroq = nama;
    return nama;
  }

  /// Panggil Groq (gratis, cepat, jatah harian besar).
  Future<String?> _panggilGroq(String prompt) async {
    final kandidat = (await _modelGroq()).take(4).toList();
    if (kandidat.isEmpty) throw 'Groq: tidak ada model tersedia';
    final catatan = <String>[];
    for (final model in kandidat) {
      try {
        final res = await http
            .post(
              Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $kGroqKey',
              },
              body: jsonEncode({
                'model': model,
                'messages': [
                  {'role': 'user', 'content': prompt}
                ],
                'temperature': 0.8,
                'max_tokens': 1000,
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final j = jsonDecode(utf8.decode(res.bodyBytes));
          final isi =
              ((j['choices'][0]['message']['content'] ?? '') as String).trim();
          if (isi.isNotEmpty) return isi;
          catatan.add('$model kosong'); // model "berpikir" saja -> coba model lain
          continue;
        }
        catatan.add('$model ${res.statusCode}');
      } catch (e) {
        catatan.add('$model $e');
      }
    }
    throw 'Groq gagal (${catatan.join('; ')})';
  }

  static String? _modelKerja; // model yang terakhir berhasil, dicoba duluan
  static List<String>? _daftarModel; // disimpan agar tidak minta berulang

  /// Minta daftar model yang BENAR-BENAR tersedia untuk kunci ini.
  Future<List<String>> _modelTersedia() async {
    if (_daftarModel != null) return _daftarModel!;
    final res = await http.get(
      Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models?pageSize=200'),
      headers: {'x-goog-api-key': kGeminiKey},
    ).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw 'Daftar model ${res.statusCode}: ${res.body.length > 150 ? res.body.substring(0, 150) : res.body}';
    }
    final j = jsonDecode(res.body);
    final nama = <String>[];
    for (final m in (j['models'] as List)) {
      final metode = (m['supportedGenerationMethods'] as List?) ?? [];
      final id = (m['name'] as String).replaceFirst('models/', '');
      if (!metode.contains('generateContent')) continue;
      if (!id.contains('flash')) continue;
      if (RegExp(r'image|tts|live|audio|robotics|computer|embedding')
          .hasMatch(id)) {
        continue;
      }
      nama.add(id);
    }
    // Urutan: model pilihan kita, lalu flash biasa (terbaru dulu), lalu lite.
    nama.sort((x, y) {
      int skor(String n) => n == kModelAI
          ? 0
          : (n.contains('omni') ? 3 : (n.contains('lite') ? 2 : 1));
      final c = skor(x).compareTo(skor(y));
      return c != 0 ? c : y.compareTo(x);
    });
    _daftarModel = nama;
    return nama;
  }

  /// Panggil Gemini langsung lewat kunci API (tanpa App Check).
  /// Memilih model dari daftar yang tersedia; jika sibuk (503/429) coba lagi.
  Future<String?> _panggilGemini(String prompt) async {
    final sw = Stopwatch()..start();
    final kandidat = (await _modelTersedia()).take(3).toList();
    if (_modelKerja != null) {
      kandidat.remove(_modelKerja);
      kandidat.insert(0, _modelKerja!);
    }
    if (kandidat.isEmpty) throw 'Tidak ada model flash untuk kunci ini';
    final catatan = <String>[];
    for (final model in kandidat) {
      for (var coba = 0; coba < 2; coba++) {
        if (sw.elapsed.inSeconds >= 12) break; // batas waktu total
        try {
          final res = await http
              .post(
                Uri.parse(
                    'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
                headers: {
                  'Content-Type': 'application/json',
                  'x-goog-api-key': kGeminiKey,
                },
                body: jsonEncode({
                  'contents': [
                    {
                      'parts': [
                        {'text': prompt}
                      ]
                    }
                  ]
                }),
              )
              .timeout(const Duration(seconds: 8));
          if (res.statusCode == 200) {
            _modelKerja = model;
            final j = jsonDecode(res.body);
            return (j['candidates'][0]['content']['parts'][0]['text'] as String)
                .trim();
          }
          catatan.add('$model ${res.statusCode}');
          if (res.statusCode == 503) {
            // Server sibuk: coba sekali lagi sebentar lagi.
            await Future.delayed(const Duration(seconds: 1));
            continue;
          }
          // 429 (jatah habis) dan lainnya: jangan diulang, langsung model lain.
          break;
        } catch (e) {
          catatan.add('$model $e');
          break;
        }
      }
    }
    throw 'Semua model gagal: ${catatan.join('; ')}';
  }

  Future<void> _buat() async {
    setState(() {
      _loading = true;
      _hasil = null;
      _fallback = false;
      _error = null;
    });

    // 1. Ambil penjualan 7 hari terakhir dan daftar menu TERBARU (harga terkini).
    final sales = await fetchSales(7);
    final snap = await menuRef().get();
    final menu = snap.docs.map(ItemMenu.fromDoc).toList();
    final byNama = <String, ItemMenu>{for (final m in menu) m.nama: m};

    // Menu terlaris yang masih ada di daftar menu.
    final top = topMenus(sales, limit: 20)
        .where((t) => byNama.containsKey(t.nama))
        .toList();
    if (top.isEmpty) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Catat penjualan dulu di tab Catat.')));
      }
      return;
    }

    // 2. Paket = 1 makanan terlaris + 1 minuman terlaris (acak dari 2 teratas
    //    supaya hasilnya bervariasi tiap kali tombol ditekan).
    ItemMenu? pilih(String kategori) {
      final c = top
          .where((t) => byNama[t.nama]!.kategori == kategori)
          .take(2)
          .toList();
      if (c.isEmpty) return null;
      return byNama[c[_rnd.nextInt(c.length)].nama];
    }

    final a = pilih('Makanan') ?? byNama[top.first.nama]!;
    ItemMenu? b = pilih('Minuman') ?? (top.length > 1 ? byNama[top[1].nama] : null);
    if (b != null && b.id == a.id) b = null;

    // Harga paket dihitung aplikasi (diskon 10%), bukan dikarang oleh AI.
    final normal = a.harga + (b?.harga ?? 0);
    final hargaPaket = ((normal * 0.9) / 500).round() * 500;
    final hemat = normal - hargaPaket;
    final paket = b == null ? a.nama : '${a.nama} + ${b.nama}';

    final tag = _platform == 'Instagram'
        ? '\n#WarungMakan #PromoHariIni'
        : (_platform == 'TikTok' ? '\n#WarungMakan #KulinerLokal #fyp' : '');
    final templates = <String>[
      'Promo hari ini! Paket $paket cuma ${rupiah(hargaPaket)} (hemat ${rupiah(hemat)}). Yuk mampir atau pesan sekarang!',
      'Lapar? Coba paket $paket, hanya ${rupiah(hargaPaket)}. Harga normal ${rupiah(normal)}. Pesan sekarang ya!',
      'Paket hemat: $paket cuma ${rupiah(hargaPaket)}. Jangan sampai kehabisan, ditunggu kedatangannya!',
      'Makan enak tanpa bikin dompet menjerit: $paket hanya ${rupiah(hargaPaket)}. Mampir ya!',
    ];
    final fallback = templates[_rnd.nextInt(templates.length)] + tag;

    final detail = StringBuffer('- ${a.nama} (${rupiah(a.harga)})');
    if (a.deskripsi.isNotEmpty) detail.write(': ${a.deskripsi}');
    if (b != null) {
      detail.write('\n- ${b.nama} (${rupiah(b.harga)})');
      if (b.deskripsi.isNotEmpty) detail.write(': ${b.deskripsi}');
    }

    final aturan = _platform == 'WhatsApp'
        ? 'Gaya pesan WhatsApp ke pelanggan, boleh 1-2 emoji, tanpa hashtag.'
        : (_platform == 'TikTok'
            ? 'Gaya singkat dan menarik untuk TikTok. Setelah ajakan, tambahkan 4-5 hashtag relevan di baris terakhir, wajib termasuk #fyp.'
            : 'Gaya caption Instagram. Setelah ajakan, tambahkan 4-5 hashtag relevan di baris terakhir (contoh: #WarungMakan #KulinerLokal).');
    final prompt = '''Kamu asisten pemasaran untuk warung makan kecil di Indonesia.
Tulis 1 caption $_platform singkat (maksimal 40 kata) dalam bahasa Indonesia yang santai dan ramah untuk promo paket "$paket" seharga ${rupiah(hargaPaket)} (harga normal ${rupiah(normal)}).
Isi paket:
$detail
Gunakan hanya data di atas. Jangan menambah diskon, hadiah, atau fakta lain.
$aturan
Akhiri teks dengan satu ajakan bertindak (hashtag, jika ada, ditaruh sesudahnya). Tulis caption-nya saja.''';

    // 3. Minta AI; jika gagal, pakai template cadangan.
    String teks;
    var pakaiFallback = false;
    String? err;
    try {
      String? t;
      final galat = <String>[];
      // Urutan: Groq (cepat) -> Gemini -> Firebase AI Logic (jika tanpa kunci).
      if (kGroqKey.isNotEmpty) {
        try {
          t = await _panggilGroq(prompt);
        } catch (e) {
          galat.add('$e');
        }
      }
      if (t == null && kGeminiKey.isNotEmpty) {
        try {
          t = await _panggilGemini(prompt);
        } catch (e) {
          galat.add('$e');
        }
      }
      if (t == null && kGroqKey.isEmpty && kGeminiKey.isEmpty) {
        final model = FirebaseAI.googleAI().generativeModel(model: kModelAI);
        final res = await model.generateContent([Content.text(prompt)]);
        t = res.text?.trim();
      }
      if (t == null && galat.isNotEmpty) throw galat.join(' | ');
      if (t == null || t.isEmpty) {
        teks = fallback;
        pakaiFallback = true;
        err = 'AI mengembalikan teks kosong';
      } else {
        teks = t;
      }
    } catch (e) {
      teks = fallback;
      pakaiFallback = true;
      err = e.toString();
    }

    if (!mounted) return;
    setState(() {
      _hasil = teks;
      _a = a;
      _b = b;
      _normal = normal;
      _harga = hargaPaket;
      _fallback = pakaiFallback;
      _error = err;
      if (err != null) debugPrint('Promo AI gagal: $err');
      _loading = false;
    });
  }

  Widget _chipPlatform(String nama, FaIconData ikon, Color warnaMerek) {
    final aktif = _platform == nama;
    return ChoiceChip(
      avatar: FaIcon(ikon, size: 18, color: aktif ? cream : warnaMerek),
      label: Text(nama),
      selected: aktif,
      showCheckmark: false,
      selectedColor: chili,
      backgroundColor: Colors.white,
      labelStyle:
          TextStyle(fontWeight: FontWeight.w700, color: aktif ? cream : ink),
      onSelected: (_) => setState(() => _platform = nama),
    );
  }

  Widget _itemPaket(ItemMenu m) {
    return Expanded(
      child: Column(
        children: [
          fotoMenu(m.foto, size: 72),
          const SizedBox(height: 6),
          Text(m.nama,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(rupiah(m.harga),
              style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ],
      ),
    );
  }

  Widget _kartuPaket() {
    final a = _a!;
    final b = _b;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFBE3B0),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('PAKET PROMO HARI INI',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: chili)),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _itemPaket(a),
              if (b != null) ...[
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Icon(Icons.add, color: ink),
                ),
                _itemPaket(b),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(rupiah(_harga),
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w800, color: chili)),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(rupiah(_normal),
                    style: const TextStyle(
                        decoration: TextDecoration.lineThrough,
                        color: Colors.black45)),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: teal, borderRadius: BorderRadius.circular(10)),
                child: Text('Hemat ${rupiah(_normal - _harga)}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kartuCaption() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFEFE3CE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_fallback ? Icons.description_outlined : Icons.auto_awesome,
                  size: 18, color: _fallback ? chili : teal),
              const SizedBox(width: 6),
              Text(
                  _fallback
                      ? 'Draf otomatis (mode cadangan)'
                      : 'Caption $_platform ditulis AI',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: _fallback ? chili : teal)),
            ],
          ),
          const SizedBox(height: 10),
          SelectableText(_hasil!,
              style: const TextStyle(fontSize: 17, height: 1.4)),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _hasil!));
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Teks disalin')));
                  },
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Salin'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : _buat,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Buat ulang'),
                ),
              ),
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
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const AppHeader(),
          const SizedBox(height: 20),
          const Text('Promo AI',
              style: TextStyle(
                  fontSize: 30, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 2),
          const Text('Promo siap posting, dibuat dari menu terlaris Anda.',
              style: TextStyle(fontSize: 14, color: Colors.black54)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: teal, borderRadius: BorderRadius.circular(20)),
            child: const Row(
              children: [
                Icon(Icons.auto_awesome, color: Colors.white, size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'AI membaca penjualan 7 hari terakhir, memilih makanan dan '
                    'minuman terlaris, lalu menulis caption. Anda tinggal '
                    'menyunting dan membagikannya.',
                    style: TextStyle(color: Colors.white, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text('Untuk platform',
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              _chipPlatform(
                  'Instagram', FontAwesomeIcons.instagram, const Color(0xFFE1306C)),
              _chipPlatform(
                  'WhatsApp', FontAwesomeIcons.whatsapp, const Color(0xFF25D366)),
              _chipPlatform('TikTok', FontAwesomeIcons.tiktok, Colors.black),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: chili,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14))),
              onPressed: _loading ? null : _buat,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.auto_awesome),
              label: Text(
                  _loading
                      ? 'AI sedang menulis caption...'
                      : (_hasil == null ? 'Buat promo' : 'Buat promo lagi'),
                  style: const TextStyle(fontSize: 18)),
            ),
          ),
          const SizedBox(height: 16),
          if (_hasil == null && !_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Column(
                children: [
                  Icon(Icons.campaign_outlined, size: 56, color: Colors.black26),
                  SizedBox(height: 8),
                  Text('Belum ada promo.\nKetuk "Buat promo" untuk mulai.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54)),
                ],
              ),
            ),
          if (_hasil != null && _a != null) ...[
            _kartuPaket(),
            const SizedBox(height: 14),
            _kartuCaption(),
          ],
          if (kTampilkanDetailError && _error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SelectableText(
                'Detail: $_error',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ),
        ],
      ),
    );
  }
}
