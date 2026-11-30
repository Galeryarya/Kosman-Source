import 'package:flutter/material.dart';
import '../data/models.dart';
import '../services/whatsapp.dart';
import 'components.dart';
import 'profile.dart';
import 'session.dart';

Future<void> messageForm(
  BuildContext context,
  Session s,
  Record row,
  MessageKind kind, {
  String? draft,
}) async {
  try {
    final phone = whatsappNumber(row.str('phone'));
    final profile = await OwnerProfile.read(s);
    if (!context.mounted) return;
    await openForm(
      context,
      'Pengingat WhatsApp',
      [
        Field(
          'recipient',
          'Nomor tujuan',
          initial: '+$phone',
          help: 'Pastikan nomor ini adalah milik penghuni yang dipilih.',
          phone: true,
        ),
        Field(
          'message',
          'Isi pesan',
          initial: draft ?? reminderMessage(kind, row, profile.display),
          multiline: true,
          help:
              'Pesan dapat disunting. Tekan Kirim di WhatsApp untuk mengirimnya.',
        ),
      ],
      (value) => openWhatsApp(value['recipient'], value['message']),
      button: 'Buka WhatsApp',
    );
  } catch (error) {
    if (context.mounted) toast(context, describeError(error));
  }
}

Widget messageButton(
  BuildContext context,
  Session s,
  Record row,
  MessageKind kind, {
  String label = 'WhatsApp',
}) => OutlinedButton.icon(
  onPressed: () => messageForm(context, s, row, kind),
  icon: const Icon(Icons.chat_bubble_outline_rounded),
  label: Text(label),
);
