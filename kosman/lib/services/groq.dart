import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/models.dart';

class GroqKeyStore {
  const GroqKeyStore();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _name = 'kosman.groq.key.v1';

  Future<String?> read() => _storage.read(key: _name);

  Future<void> save(String value) {
    final key = value.trim();
    if (!RegExp(r'^gsk_[A-Za-z0-9_-]{16,200}$').hasMatch(key)) {
      throw const KosmanError('Format API key Groq tidak dikenali.');
    }
    return _storage.write(key: _name, value: key);
  }

  Future<void> remove() => _storage.delete(key: _name);
}

typedef GroqTurn = ({bool user, String text});

class GroqClient {
  const GroqClient();

  static const _model = 'openai/gpt-oss-20b';
  static final _url = Uri.https('api.groq.com', '/openai/v1/chat/completions');
  static const _timeout = Duration(seconds: 20);

  Future<String> chat(String key, List<GroqTurn> turns) => _complete(
    key,
    'Jawab dengan bahasa Indonesia natural. Kamu boleh membahas topik umum, '
    'memberi ide, rekomendasi, dan membantu menyusun teks. Kamu tidak punya '
    'akses ke data operasional Kosman. Untuk hal yang membutuhkan data asli, '
    'arahkan pengguna ke pertanyaan data lokal. Jangan mengaku telah mengirim '
    'pesan, menyimpan transaksi, atau memeriksa data di HP.',
    turns.reversed.take(8).toList().reversed,
  );

  Future<String> reminder(String key, DraftTone tone) async {
    final text = await _complete(
      key,
      'Tulis hanya isi pesan WA pengingat tagihan kos. Bahasa Indonesia hangat '
      'dan sopan. Pertahankan [NAMA] dan [SISA_TAGIHAN] persis satu kali. '
      'Jangan menambah angka, tanggal, tautan, detail pembayaran, atau '
      'menyuruh penghuni segera membayar.',
      [
        (
          user: true,
          text:
              'Sapa Kak [NAMA] dan sebut sisa tagihan [SISA_TAGIHAN]. '
              'Gaya ${tone.label.toLowerCase()}, maksimal ${tone.maxWords} kata.',
        ),
      ],
    );
    return checkedDraft(text, tone);
  }

  Future<String> _complete(
    String key,
    String instruction,
    Iterable<GroqTurn> turns,
  ) async {
    final http = HttpClient()..connectionTimeout = _timeout;
    http.userAgent = 'Kosman/0.6.0 (Android)';
    try {
      final request = await http.postUrl(_url).timeout(_timeout);
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
      request.write(
        jsonEncode({
          'model': _model,
          'messages': [
            {'role': 'system', 'content': instruction},
            for (final turn in turns)
              {'role': turn.user ? 'user' : 'assistant', 'content': turn.text},
          ],
          'max_completion_tokens': 780,
        }),
      );
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw KosmanError(switch (response.statusCode) {
          401 || 403 => 'Groq menolak akses. Periksa API key dan akses akun.',
          429 =>
            'Kuota Groq habis. Coba lagi nanti. Data kos tetap bisa dicek.',
          _ => 'Groq sedang tidak tersedia. Coba lagi nanti.',
        });
      }
      final body = await utf8.decoder.bind(response).join().timeout(_timeout);
      final data = jsonDecode(body) as Map<String, dynamic>;
      final choices = data['choices'] as List<dynamic>;
      final answer = (choices.first['message']['content'] as String? ?? '')
          .trim();
      if (answer.isEmpty || answer.length > 4000) {
        throw const KosmanError('Jawaban Groq kosong atau terlalu panjang.');
      }
      return answer;
    } on TimeoutException {
      throw const KosmanError('Groq terlalu lama merespons. Coba lagi nanti.');
    } on IOException {
      throw const KosmanError(
        'Tidak dapat terhubung ke Groq. Periksa internet.',
      );
    } on FormatException {
      throw const KosmanError('Jawaban Groq tidak dapat dibaca.');
    } on StateError {
      throw const KosmanError('Jawaban Groq tidak dapat dibaca.');
    } on TypeError {
      throw const KosmanError('Jawaban Groq tidak dapat dibaca.');
    } finally {
      http.close(force: true);
    }
  }
}

enum DraftTone {
  warm('Ramah', 45),
  short('Singkat', 18),
  formal('Formal', 45);

  const DraftTone(this.label, this.maxWords);
  final String label;
  final int maxWords;
}

String checkedDraft(String draft, DraftTone tone) {
  final text = draft.trim();
  final residual = text
      .replaceFirst('[NAMA]', '')
      .replaceFirst('[SISA_TAGIHAN]', '');
  if (!text.contains('[NAMA]') ||
      !text.contains('[SISA_TAGIHAN]') ||
      RegExp(
        r'[\[\]\d]|https?://|www\.',
        caseSensitive: false,
      ).hasMatch(residual) ||
      text.split(RegExp(r'\s+')).length > tone.maxWords) {
    throw const KosmanError(
      'Draf Groq perlu diperiksa. Draf standar tersedia.',
    );
  }
  return text;
}

String fillDraft(String draft, Record bill) => draft.replaceAllMapped(
  RegExp(r'\[NAMA\]|\[SISA_TAGIHAN\]'),
  (match) =>
      match[0] == '[NAMA]' ? bill.str('tenant') : rupiah(bill.num('balance')),
);
