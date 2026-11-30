import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show MethodChannel;

import '../data/models.dart';
import '../data/store.dart';
import 'security.dart';

Future<AttachmentInput?> pickAttachment() => pickFile(limit: 5 * 1024 * 1024);

Future<AttachmentInput?> pickFile({required int limit}) async {
  try {
    final result = await FilePicker.platform.pickFiles();
    if (result == null) return null;
    final selected = result.files.single;
    if (selected.path == null) {
      throw const KosmanError('File tidak dapat dibuka.');
    }
    final file = File(selected.path!);
    final actual = await file.length();
    if (actual == 0 || actual > limit) {
      throw KosmanError(
        'Pilih file dengan ukuran maksimal ${limit ~/ (1024 * 1024)} MB.',
      );
    }
    return AttachmentInput(selected.name, await file.readAsBytes());
  } finally {
    if (Platform.isAndroid) await FilePicker.platform.clearTemporaryFiles();
  }
}

Future<bool> saveFile(String name, Uint8List bytes) async {
  final destination = await FilePicker.platform.saveFile(
    dialogTitle: 'Simpan file',
    fileName: name,
    bytes: bytes,
  );
  return destination != null;
}

class BackupService {
  BackupService(this.store);
  final Store store;
  static const maxFileSize = 48 * 1024 * 1024;
  static const _marker = 'KOSMAN-BACKUP-1';
  static final _kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 210000,
    bits: 256,
  );
  static final _cipher = AesGcm.with256bits();

  Future<Uint8List> export(String password) async {
    if (password.length < 8) {
      throw const KosmanError(
        'Gunakan kata sandi cadangan minimal 8 karakter.',
      );
    }
    final data = await store.snapshot();
    final salt = randomBytes(24);
    final box = await _cipher.encrypt(
      utf8.encode(jsonEncode({'created': stamp(), 'data': data})),
      secretKey: await _derive(password, salt),
      aad: utf8.encode(_marker),
    );
    final bytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'type': _marker,
          'salt': base64Encode(salt),
          'nonce': base64Encode(box.nonce),
          'mac': base64Encode(box.mac.bytes),
          'content': base64Encode(box.cipherText),
        }),
      ),
    );
    if (bytes.length > maxFileSize) {
      throw const KosmanError('Ukuran cadangan melebihi batas 48 MB.');
    }
    return bytes;
  }

  Future<Map<String, dynamic>> decode(Uint8List input, String password) async {
    if (input.length > maxFileSize) {
      throw const KosmanError('File cadangan melebihi batas 48 MB.');
    }
    try {
      final envelope = jsonDecode(utf8.decode(input)) as Map<String, dynamic>;
      if (envelope['type'] != _marker) throw const FormatException();
      final salt = base64Decode(envelope['salt'] as String);
      final nonce = base64Decode(envelope['nonce'] as String);
      final mac = base64Decode(envelope['mac'] as String);
      if (salt.length != 24 || nonce.length != 12 || mac.length != 16) {
        throw const FormatException();
      }
      final box = SecretBox(
        base64Decode(envelope['content'] as String),
        nonce: nonce,
        mac: Mac(mac),
      );
      final plain = await _cipher.decrypt(
        box,
        secretKey: await _derive(password, salt),
        aad: utf8.encode(_marker),
      );
      final content = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
      return content['data'] as Map<String, dynamic>;
    } on SecretBoxAuthenticationError {
      throw const KosmanError('Kata sandi salah atau isi cadangan rusak.');
    } on FormatException {
      throw const KosmanError('Format cadangan Kosman tidak valid.');
    } on TypeError {
      throw const KosmanError('Struktur cadangan Kosman tidak valid.');
    }
  }

  Future<SecretKey> _derive(String password, List<int> salt) =>
      _kdf.deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
}

Future<AttachmentInput?> takePhoto() async {
  final result = await const MethodChannel(
    'id.kosman/device',
  ).invokeMapMethod<String, dynamic>('takePhoto');
  if (result == null) return null;
  return AttachmentInput(
    result['name'] as String,
    result['bytes'] as Uint8List,
  );
}
