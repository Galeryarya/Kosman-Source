import 'package:flutter/services.dart';
import '../data/models.dart';

String whatsappNumber(String input) {
  final raw = input.trim();
  if (!RegExp(r'^\+?[0-9 ()-]+$').hasMatch(raw)) {
    throw const KosmanError(
      'Isi nomor WhatsApp yang valid pada profil penghuni.',
    );
  }
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('0')) {
    digits = '62${digits.substring(1)}';
  } else if (!raw.startsWith('+') && digits.startsWith('8')) {
    digits = '62$digits';
  }
  if (digits.length < 8 || digits.length > 15 || digits.startsWith('0')) {
    throw const KosmanError('Nomor WhatsApp belum valid.');
  }
  return digits;
}

Uri whatsappUri(String phone, String message) =>
    Uri.https('wa.me', '/${whatsappNumber(phone)}', {'text': message});

enum MessageKind { lease, bill, payment, renewal, visit, prospect }

String reminderMessage(MessageKind kind, Record row, String owner) {
  final context = '${row.str('room')} di ${row.str('property')}';
  final name = [MessageKind.visit, MessageKind.prospect].contains(kind)
      ? row.str('name')
      : row.str('tenant');
  final intro = 'Halo Kak $name,';
  final body = switch (kind) {
    MessageKind.lease =>
      daysRemaining(row.str('end')) < 0
          ? 'Masa sewa $context telah berakhir pada ${dateLabel(row.str('end'))} (${remainingLabel(row.str('end'))}). Mohon konfirmasi perpanjangan atau checkout.'
          : 'Masa sewa $context akan berakhir pada ${dateLabel(row.str('end'))} (${remainingLabel(row.str('end'))}). Apakah Kakak ingin memperpanjang sewa?',
    MessageKind.bill =>
      'Kami mengingatkan bahwa sisa pembayaran $context adalah ${rupiah(row.num('balance'))}, jatuh tempo ${dateLabel(row.str('due'))}${daysRemaining(row.str('due')) < 0 ? ' (terlambat ${-daysRemaining(row.str('due'))} hari)' : ''}. Mohon konfirmasi pembayaran.',
    MessageKind.payment =>
      'Pembayaran ${rupiah(row.num('amount'))} untuk $context telah dicatat pada ${dateLabel(row.str('date'))}. ${row.num('bill_balance') == 0 ? 'Tagihan sudah lunas.' : 'Sisa tagihan ${rupiah(row.num('bill_balance'))}.'} Terima kasih atas pembayaran Kakak.',
    MessageKind.prospect =>
      'Kami ingin menindaklanjuti minat Kakak untuk ${row.str('room').isEmpty ? 'sewa kamar kos' : context}. Apakah Kakak masih mencari kamar?',
    MessageKind.visit =>
      'Kami mengingatkan jadwal survei ${row.str('room').isEmpty ? 'kos' : context} pada ${dateLabel(row.str('visit'))}. Mohon konfirmasi apakah jadwalnya masih sesuai.',
    MessageKind.renewal =>
      'Masa sewa $context telah diperbarui hingga ${dateLabel(row.str('end'))}. Terima kasih.',
  };
  return '$intro\n\n$body\n\nTerima kasih.\n$owner';
}

Future<void> openWhatsApp(String phone, String message) async {
  final uri = whatsappUri(phone, message);
  try {
    await const MethodChannel(
      'id.kosman/device',
    ).invokeMethod<bool>('openWhatsApp', {'uri': uri.toString()});
  } on PlatformException {
    throw const KosmanError(
      'WhatsApp tidak dapat dibuka. Periksa aplikasi WhatsApp pada perangkat.',
    );
  }
}
