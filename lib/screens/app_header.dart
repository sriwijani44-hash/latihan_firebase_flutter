import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data.dart';

String namaPemilik(Map<String, dynamic> pr) {
  final n = ((pr['nama'] ?? '') as String).trim();
  if (n.isNotEmpty) return n;
  final e = FirebaseAuth.instance.currentUser?.email ?? '';
  final x = e.split('@').first;
  if (x.isEmpty) return 'Pemilik Warung';
  return x[0].toUpperCase() + x.substring(1);
}

Widget avatarProfil(String foto, double size) {
  return ClipOval(
    child: SizedBox(
      width: size,
      height: size,
      child: foto.isEmpty
          ? Container(
              color: Colors.white,
              child: Icon(Icons.person_outline, color: ink, size: size * 0.55))
          : fotoMenu(foto, size: size),
    ),
  );
}

/// Ubah email akun TANPA kehilangan data (data menempel ke ID akun).
/// Firebase mengirim tautan verifikasi ke email baru; setelah diklik,
/// login memakai email baru dengan sandi yang sama.
Future<void> ubahEmail(BuildContext context) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null || user.email == null) return;
  final emailBaru = TextEditingController();
  final sandi = TextEditingController();
  final fk = GlobalKey<FormState>();
  var lihat = false;
  String? error;
  var proses = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: const Text('Ubah email akun'),
        content: SingleChildScrollView(
          child: Form(
            key: fk,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Email sekarang: ${user.email}',
                    style: const TextStyle(fontSize: 12, color: Colors.black54)),
                const SizedBox(height: 4),
                const Text(
                    'Data menu, stok, dan penjualan tetap ada. Setelah '
                    'disimpan, buka email baru dan klik tautan verifikasi.',
                    style: TextStyle(fontSize: 12, color: Colors.black54)),
                TextFormField(
                  controller: emailBaru,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email baru'),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    return (!t.contains('@') || !t.contains('.'))
                        ? 'Email tidak valid'
                        : null;
                  },
                ),
                TextFormField(
                  controller: sandi,
                  obscureText: !lihat,
                  decoration: InputDecoration(
                    labelText: 'Sandi akun sekarang',
                    suffixIcon: IconButton(
                      icon: Icon(
                          lihat ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setS(() => lihat = !lihat),
                    ),
                  ),
                  validator: (v) =>
                      (v ?? '').isEmpty ? 'Isi sandi untuk konfirmasi' : null,
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(error!,
                        style: const TextStyle(color: chili, fontSize: 12)),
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
            onPressed: proses
                ? null
                : () async {
                    if (!fk.currentState!.validate()) return;
                    setS(() {
                      proses = true;
                      error = null;
                    });
                    try {
                      await user.reauthenticateWithCredential(
                          EmailAuthProvider.credential(
                              email: user.email!, password: sandi.text));
                      await user.verifyBeforeUpdateEmail(emailBaru.text.trim());
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            duration: Duration(seconds: 8),
                            content: Text(
                                'Tautan verifikasi dikirim ke email baru. '
                                'Klik tautan itu, lalu login ulang dengan '
                                'email baru.')));
                      }
                    } on FirebaseAuthException catch (e) {
                      setS(() {
                        proses = false;
                        error = (e.code == 'wrong-password' ||
                                e.code == 'invalid-credential')
                            ? 'Sandi salah.'
                            : (e.code == 'email-already-in-use'
                                ? 'Email itu sudah dipakai akun lain.'
                                : 'Gagal: ${e.code}');
                      });
                    } catch (e) {
                      setS(() {
                        proses = false;
                        error = 'Gagal: $e';
                      });
                    }
                  },
            child: Text(proses ? 'Memproses...' : 'Simpan'),
          ),
        ],
      ),
    ),
  );
}

Future<void> editProfil(BuildContext context, Map<String, dynamic> pr) async {
  final nama = TextEditingController(text: (pr['nama'] ?? '') as String);
  final warung = TextEditingController(text: (pr['warung'] ?? '') as String);
  var foto = (pr['foto'] ?? '') as String;
  String? err;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: const Text('Profil pemilik'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              avatarProfil(foto, 96),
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
                        maxWidth: 300,
                        maxHeight: 300,
                        imageQuality: 60,
                      );
                      if (x == null) return;
                      final bytes = await x.readAsBytes();
                      if (bytes.length > 300 * 1024) {
                        setS(() => err = 'Foto terlalu besar. Pilih yang lain.');
                        return;
                      }
                      setS(() {
                        foto = base64Encode(bytes);
                        err = null;
                      });
                    },
                  ),
                  if (foto.isNotEmpty)
                    TextButton(
                        onPressed: () => setS(() => foto = ''),
                        child: const Text('Hapus')),
                ],
              ),
              if (err != null)
                Text(err!, style: const TextStyle(color: chili, fontSize: 13)),
              TextField(
                controller: nama,
                decoration: const InputDecoration(labelText: 'Nama pemilik'),
              ),
              TextField(
                controller: warung,
                decoration: const InputDecoration(labelText: 'Nama warung'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: chili),
            onPressed: () async {
              await profilRef().set({
                'nama': nama.text.trim(),
                'warung': warung.text.trim(),
                'foto': foto,
              });
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}


/// Bagian atas aplikasi: logo + foto profil (ketuk untuk ubah profil / keluar).
class AppHeader extends StatelessWidget {
  const AppHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: profilRef().snapshots(),
      builder: (context, ps) {
        final pr = ps.data?.data() ?? <String, dynamic>{};
        return Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                  color: chili, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.storefront, color: cream),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('UMKM',
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800, color: ink)),
                Row(
                  children: [
                    Text('SmartAI',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: chili)),
                    SizedBox(width: 3),
                    Icon(Icons.auto_awesome, size: 13, color: teal),
                  ],
                ),
              ],
            ),
            const Spacer(),
            PopupMenuButton<String>(
              tooltip: 'Akun',
              onSelected: (v) {
                if (v == 'profil') editProfil(context, pr);
                if (v == 'email') ubahEmail(context);
                if (v == 'keluar') FirebaseAuth.instance.signOut();
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                    enabled: false,
                    child: Text(FirebaseAuth.instance.currentUser?.email ?? '')),
                const PopupMenuItem(value: 'profil', child: Text('Ubah profil')),
                const PopupMenuItem(value: 'email', child: Text('Ubah email')),
                const PopupMenuItem(value: 'keluar', child: Text('Keluar')),
              ],
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE2D0B4), width: 2),
                ),
                child: avatarProfil((pr['foto'] ?? '') as String, 38),
              ),
            ),
          ],
        );
      },
    );
  }
}
