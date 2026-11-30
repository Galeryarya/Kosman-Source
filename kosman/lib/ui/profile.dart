import 'package:flutter/material.dart';
import '../data/models.dart';
import 'components.dart';
import 'session.dart';

const salutations = {'name': 'Nama saja', 'bapak': 'Bapak', 'ibu': 'Ibu'};

class OwnerProfile {
  const OwnerProfile(this.name, this.salutation);
  final String name;
  final String salutation;
  String get display {
    final title = salutations[salutation];
    return name.isEmpty
        ? 'Pemilik kos'
        : title == null || salutation == 'name'
        ? name
        : '$title $name';
  }

  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2);
    return parts.map((s) => s.characters.first.toUpperCase()).join();
  }

  static Future<OwnerProfile> read(Session s) async {
    final name = await s.store.setting('owner');
    final selected = await s.store.setting('owner_salutation', 'name');
    return OwnerProfile(
      name,
      salutations.containsKey(selected) ? selected : 'name',
    );
  }

  static Future<void> save(Session s, String name, String salutation) async {
    if (!salutations.containsKey(salutation)) {
      throw const KosmanError('Pilih sapaan yang tersedia.');
    }
    await s.store.db.transaction(() async {
      await s.store.setSetting('owner', name.trim());
      await s.store.setSetting('owner_salutation', salutation);
    });
  }
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar(this.initials, {super.key, this.size = 48});
  final String initials;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: sage, shape: BoxShape.circle),
    child: initials.isEmpty
        ? Icon(Icons.person_outline_rounded, size: size * .48, color: forest)
        : Text(
            initials,
            style: TextStyle(
              color: forest,
              fontWeight: FontWeight.w700,
              fontSize: size * .32,
            ),
          ),
  );
}

Future<void> profileForm(
  BuildContext context,
  Session s,
  OwnerProfile profile,
) => edit(context, s, 'Profil pemilik', [
  Field('owner', 'Nama pemilik', initial: profile.name),
  Field(
    'salutation',
    'Sapaan',
    kind: FieldKind.choice,
    initial: profile.salutation,
    options: salutations,
    help: 'Sapaan ini ditampilkan pada beranda.',
  ),
], (v) => OwnerProfile.save(s, v['owner'], v['salutation']));
