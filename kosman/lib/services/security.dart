import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/models.dart';

List<int> randomBytes(int length) {
  final random = Random.secure();
  return List.generate(length, (_) => random.nextInt(256));
}

class PinService {
  PinService({
    this.storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
    ),
  });

  final FlutterSecureStorage storage;
  static const _key = 'kosman.pin.v1';
  static final _kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 120000,
    bits: 256,
  );

  Future<Map<String, dynamic>?> _read() async {
    final record = await storage.read(key: _key);
    return record == null ? null : jsonDecode(record) as Map<String, dynamic>;
  }

  Future<void> _write(Map<String, dynamic> value) =>
      storage.write(key: _key, value: jsonEncode(value));

  Future<bool> hasPin() async => await _read() != null;

  Future<void> create(String pin, {String? oldPin}) async {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw const KosmanError('PIN harus terdiri dari 4 angka.');
    }
    if (await hasPin()) {
      if (oldPin == null) throw const KosmanError('PIN lama wajib diisi.');
      await unlock(oldPin);
    }
    final salt = randomBytes(24);
    final hash = await _hash(pin, salt);
    await _write({
      'salt': base64Encode(salt),
      'hash': base64Encode(hash),
      'attempts': 0,
      'until': 0,
    });
  }

  Future<void> unlock(String pin) async {
    final record = await _read();
    if (record == null) throw const KosmanError('Buat PIN terlebih dahulu.');
    final now = DateTime.now().millisecondsSinceEpoch;
    final until = record['until'] as int;
    if (now < until) {
      final seconds = ((until - now) / 1000).ceil();
      throw KosmanError('Akses terkunci. Coba lagi dalam $seconds detik.');
    }
    final hash = await _hash(pin, base64Decode(record['salt'] as String));
    final expected = base64Decode(record['hash'] as String);
    var diff = 0;
    for (var index = 0; index < expected.length; index++) {
      diff |= hash[index] ^ expected[index];
    }
    if (diff == 0) {
      await _write({...record, 'until': 0, 'attempts': 0});
      return;
    }
    final attempts = (until == 0 ? record['attempts'] as int : 0) + 1;
    await _write({
      ...record,
      'attempts': attempts,
      'until': attempts >= 5 ? now + 300000 : 0,
    });
    if (attempts >= 5) {
      throw const KosmanError('Akses terkunci selama 5 menit.');
    }
    throw KosmanError('PIN salah. Sisa percobaan ${5 - attempts}.');
  }

  Future<List<int>> _hash(String pin, List<int> salt) async {
    final key = await _kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: salt,
    );
    return key.extractBytes();
  }
}
