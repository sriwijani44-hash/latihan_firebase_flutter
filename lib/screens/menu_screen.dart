import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data.dart';
import 'app_header.dart';

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  String _filter = 'Semua';

  Future<void> _form(BuildContext context, {ItemMenu? item}) async {
    final nama = TextEditingController(text: item?.nama ?? '');
    final harga =
        TextEditingController(text: item == null ? '' : item.harga.toString());
    final deskripsi = TextEditingController(text: item?.deskripsi ?? '');
    final stok = TextEditingController(
        text: item == null ? '20' : (item.stok?.toString() ?? ''));
    var kategori = item?.kategori ?? 'Makanan';
    var foto = item?.foto ?? ''; // foto disimpan sebagai teks base64
    String? fotoError;
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(item == null ? 'Tambah menu' : 'Ubah menu'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  fotoMenu(foto, size: 110),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.photo_library),
                        label: Text(foto.isEmpty ? 'Pilih foto' : 'Ganti foto'),
                        onPressed: () async {
                          final x = await ImagePicker().pickImage(
                            source: ImageSource.gallery,
                            maxWidth: 400,
                            maxHeight: 400,
                            imageQuality: 60,
                          );
                          if (x == null) return;
                          final bytes = await x.readAsBytes();
                          // Batas dokumen Firestore 1 MB, jadi foto harus kecil.
                          if (bytes.length > 600 * 1024) {
                            setS(() => fotoError =
                                'Foto terlalu besar. Pilih foto lain yang lebih kecil.');
                            return;
                          }
                          setS(() {
                            foto = base64Encode(bytes);
                            fotoError = null;
                          });
                        },
                      ),
                      if (foto.isNotEmpty)
                        TextButton(
                          onPressed: () => setS(() => foto = ''),
                          child: const Text('Hapus'),
                        ),
                    ],
                  ),
                  if (fotoError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(fotoError!,
                          style: const TextStyle(color: chili, fontSize: 13)),
                    ),
                  TextFormField(
                    controller: nama,
                    decoration: const InputDecoration(labelText: 'Nama menu'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                  ),
                  TextFormField(
                    controller: harga,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Harga (Rp)'),
                    validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                        ? 'Isi harga dengan angka'
                        : null,
                  ),
                  TextFormField(
                    controller: stok,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Stok (porsi / gelas)'),
                    validator: (v) => (int.tryParse(v ?? '') ?? -1) < 0
                        ? 'Isi stok dengan angka'
                        : null,
                  ),
                  TextFormField(
                    controller: deskripsi,
                    maxLength: 60,
                    decoration: const InputDecoration(
                        labelText: 'Deskripsi singkat (opsional)',
                        hintText: 'Contoh: pedas, porsi besar'),
                  ),
                  DropdownButtonFormField<String>(
                    value: kategori,
                    decoration: const InputDecoration(labelText: 'Kategori'),
                    items: const [
                      DropdownMenuItem(value: 'Makanan', child: Text('Makanan')),
                      DropdownMenuItem(value: 'Minuman', child: Text('Minuman')),
                      DropdownMenuItem(value: 'Snack', child: Text('Snack')),
                    ],
                    onChanged: (v) => setS(() => kategori = v ?? kategori),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: chili),
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final data = {
                  'nama': nama.text.trim(),
                  'harga': int.parse(harga.text),
                  'kategori': kategori,
                  'deskripsi': deskripsi.text.trim(),
                  'foto': foto,
                  'stok': int.parse(stok.text),
                };
                if (item == null) {
                  await menuRef().add(data);
                } else {
                  await menuRef().doc(item.id).update(data);
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _hapus(BuildContext context, ItemMenu m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus menu?'),
        content: Text('${m.nama} akan dihapus dari daftar menu.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Hapus')),
        ],
      ),
    );
    if (ok == true) await menuRef().doc(m.id).delete();
  }


  Widget _banner(List<ItemMenu> menu) {
    final dgFoto = [
      ...menu.where((m) => m.kategori == 'Makanan' && m.foto.isNotEmpty),
      ...menu.where((m) => m.foto.isNotEmpty),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFBE3B0),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('TEMAN USAHA ANDA',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: chili)),
                SizedBox(height: 6),
                Text('Dari dapur kecil,\njadi untung besar.',
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                        color: ink)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ClipOval(
            child: SizedBox(
              width: 84,
              height: 84,
              child: dgFoto.isEmpty
                  ? Container(
                      color: const Color(0xFFF2D58F),
                      child: const Icon(Icons.ramen_dining,
                          size: 44, color: chili))
                  : fotoMenu(dgFoto.first.foto, size: 84),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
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

            final List<Object> baris = _filter == 'Semua'
                ? kelompokkanMenu(menu)
                : (menu.where((m) => m.kategori == _filter).toList()
                  ..sort((a, b) =>
                      a.nama.toLowerCase().compareTo(b.nama.toLowerCase())));

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                const AppHeader(),
                const SizedBox(height: 20),
                StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: profilRef().snapshots(),
                  builder: (context, ps) {
                    final pr = ps.data?.data() ?? <String, dynamic>{};
                    final warung = ((pr['warung'] ?? '') as String).trim();
                    return Text(
                        'Selamat datang, ${namaPemilik(pr)}'
                        '${warung.isEmpty ? '' : ' · $warung'}',
                        style: const TextStyle(
                            fontSize: 14, color: Colors.black54));
                  },
                ),
                const SizedBox(height: 2),
                const Text('Menu Warung',
                    style: TextStyle(
                        fontSize: 30, fontWeight: FontWeight.w800, color: ink)),
                const SizedBox(height: 2),
                const Text('Menu enak, usaha makin laris.',
                    style: TextStyle(fontSize: 14, color: Colors.black54)),
                const SizedBox(height: 16),
                _banner(menu),
                if (menu.any((m) => m.stok == null))
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.inventory_2_outlined),
                      label: const Text('Atur stok awal semua menu (20)'),
                      onPressed: () async {
                        final b = FirebaseFirestore.instance.batch();
                        for (final m in menu.where((m) => m.stok == null)) {
                          b.update(menuRef().doc(m.id), {'stok': 20});
                        }
                        await b.commit();
                      },
                    ),
                  ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Text('Daftar menu',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: ink)),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                          color: sand, borderRadius: BorderRadius.circular(10)),
                      child: Text('${menu.length}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final k in ['Semua', ...urutanKategori])
                      ChoiceChip(
                        label: Text(k),
                        selected: _filter == k,
                        selectedColor: chili,
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: _filter == k ? cream : ink),
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _filter = k),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                if (baris.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Belum ada menu di sini.\nKetuk "Tambah menu" untuk mulai.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16),
                    ),
                  ),
                for (final b in baris)
                  if (b is String)
                    judulKategori(b)
                  else
                    _kartu(context, b as ItemMenu),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: chili,
        foregroundColor: cream,
        onPressed: () => _form(context),
        icon: const Icon(Icons.add),
        label: const Text('Tambah menu'),
      ),
    );
  }

  Widget _kartu(BuildContext context, ItemMenu m) {
    return Card(
      color: sand,
      elevation: 0,
      child: ListTile(
        leading: fotoMenu(m.foto),
        title: Text(m.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${m.kategori} · ${rupiah(m.harga)}'
            '${m.stok == null ? '' : (m.stok! <= 0 ? ' · Habis' : ' · Stok ${m.stok}')}'
            '${m.deskripsi.isEmpty ? '' : '\n${m.deskripsi}'}'),
        isThreeLine: m.deskripsi.isNotEmpty,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () => _form(context, item: m),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _hapus(context, m),
            ),
          ],
        ),
      ),
    );
  }
}
