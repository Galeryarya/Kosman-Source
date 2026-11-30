import 'dart:typed_data';

import 'package:excel/excel.dart' show Excel, TextCellValue;
import 'package:flutter/material.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../services/files.dart';
import '../services/import_excel.dart';
import 'assistant_bubble.dart';
import 'components.dart';
import 'session.dart';

Future<void> bulkRooms(BuildContext context, Session s, String property) async {
  final defaults = await s.store.propertyDefaults(property);
  if (!context.mounted) return;
  await edit(
    context,
    s,
    'Tambah kamar massal',
    [
      const Field('prefix', 'Awalan kamar', initial: 'Kamar'),
      const Field(
        'start',
        'Nomor awal',
        initial: '101',
        kind: FieldKind.integer,
      ),
      const Field(
        'count',
        'Jumlah kamar',
        initial: '10',
        kind: FieldKind.integer,
      ),
      Field(
        'rate',
        'Tarif per bulan',
        kind: FieldKind.money,
        initial: defaults.$1 > 0 ? defaults.$1.toString() : '',
      ),
      Field(
        'notes',
        'Fasilitas dan catatan',
        initial: defaults.$2,
        required: false,
        multiline: true,
      ),
    ],
    (v) async {
      final start = int.tryParse(v['start']);
      final count = int.tryParse(v['count']);
      if (start == null ||
          start < 0 ||
          start > 999999 ||
          count == null ||
          count < 1 ||
          count > 500) {
        throw const KosmanError(
          'Isi nomor awal dan jumlah 1–500 kamar dengan benar.',
        );
      }
      final padded = v['start'].length;
      final items = <Record>[
        for (var i = 0; i < count; i++)
          {
            'name':
                "${v['prefix']} ${(start + i).toString().padLeft(padded, '0')}",
            'rate': v.amount('rate'),
            'notes': v['notes'],
          },
      ];
      if (!context.mounted) throw const KosmanError('Halaman sudah ditutup.');
      final approved = await confirm(
        context,
        'Pratinjau $count kamar',
        '${items.first.str('name')} – ${items.last.str('name')}\nTarif ${rupiah(v.amount('rate'))}/bulan\nNama yang sama akan membatalkan impor seluruh daftar.',
        'Buat kamar',
      );
      if (!approved) throw const KosmanError('Pembuatan dibatalkan.');
      await s.store.addRooms(property, items);
    },
    button: 'Tinjau daftar kamar',
  );
}

class ExcelImportPage extends StatefulWidget {
  const ExcelImportPage(this.kind, {super.key, this.property});
  final ImportKind kind;
  final String? property;
  @override
  State<ExcelImportPage> createState() => _ExcelImportPageState();
}

class _ExcelImportPageState extends State<ExcelImportPage> {
  List<ImportSheet> sheets = [];
  ImportSheet? sheet;
  final headers = <String, int>{};
  final mappings = <String, Map<String, int>>{};
  final adjusted = <String, ImportInput>{};
  final skipped = <String>{};
  final reuse = <String>{};
  List<ImportOutcome> results = [];
  String? filename, error, summary;
  bool busy = false;
  bool importRooms = false;
  bool newProperties = false;
  bool completed = false;
  bool issuesOnly = false;
  int visibleCount = 35;

  ImportKind get kind => widget.kind;
  ImportSheet? get roomSheet =>
      sheets.where((s) => importKey(s.name) == 'kamar').firstOrNull;
  int headerFor(ImportSheet tab, ImportKind type) =>
      headers[tab.name] ?? tab.headerIndex(type);
  Map<String, int> mappingFor(ImportSheet tab, ImportKind type) =>
      mappings[tab.name] ?? tab.mapping(type, headerFor(tab, type));

  List<String> unmappedHeaders(ImportSheet tab, ImportKind type) {
    final titles = tab.headers(headerFor(tab, type));
    final assigned = mappingFor(tab, type).values.toSet();
    return [
      for (var i = 0; i < titles.length; i++)
        if (!assigned.contains(i) && titles[i].isNotEmpty) titles[i],
    ];
  }

  List<ImportInput> batch() {
    final current = sheet;
    if (current == null) return [];
    final room = roomSheet;
    final all = [
      if (importRooms && room != null && room != current)
        ...room.inputs(
          ImportKind.rooms,
          headerFor(room, ImportKind.rooms),
          mappingFor(room, ImportKind.rooms),
        ),
      ...current.inputs(
        kind,
        headerFor(current, kind),
        mappingFor(current, kind),
      ),
    ];
    return [for (final row in all) adjusted[row.id] ?? row];
  }

  Future<void> review(Session session) async {
    final rows = batch();
    if (rows.isEmpty) {
      throw const KosmanError('Belum ada baris data di bawah judul kolom.');
    }
    final preview = await session.store.processImport(
      rows,
      property: widget.property,
      skipped: skipped,
      reuse: reuse,
      allowNewProperties: newProperties,
      preview: true,
    );
    if (mounted) setState(() => results = preview);
  }

  Future<void> run(
    Future<void> Function(Session) action, {
    bool clear = true,
  }) async {
    if (busy) return;
    final session = SessionScope.of(context);
    setState(() {
      busy = true;
      error = null;
      if (clear) {
        results = [];
        completed = false;
        summary = null;
      }
    });
    try {
      await action(session);
    } catch (issue) {
      if (mounted) setState(() => error = describeError(issue));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void resetRows() {
    adjusted.clear();
    skipped.clear();
    reuse.clear();
    visibleCount = 35;
    issuesOnly = false;
  }

  Future<void> pick() => run((session) async {
    final selected = await pickFile(limit: 5 * 1024 * 1024);
    if (!mounted) return;
    if (selected == null) {
      if (sheet != null && !completed) await review(session);
      return;
    }
    setState(() {
      sheets = [];
      sheet = null;
      mappings.clear();
      headers.clear();
      resetRows();
      filename = selected.name;
      importRooms = false;
      newProperties = false;
    });
    final found = readImportWorkbook(selected.bytes);
    final preferred = kind == ImportKind.tenants ? 'penghuni' : 'kamar';
    setState(() {
      sheets = found;
      sheet =
          found.where((s) => importKey(s.name) == preferred).firstOrNull ??
          found.first;
      final rooms = roomSheet;
      importRooms =
          kind == ImportKind.tenants &&
          rooms != null &&
          rooms != sheet &&
          rooms.rows.length > rooms.headerIndex(ImportKind.rooms) + 1;
    });
    await review(session);
  });

  Future<void> mapColumns(ImportSheet tab, ImportKind type) async {
    var header = headerFor(tab, type);
    final headingOptions = {
      for (var i = 0; i < tab.rows.length && i < 20; i++)
        '$i':
            'Baris ${i + 1} · ${tab.headers(i).where((value) => value.isNotEmpty).take(3).join(' / ')}',
    };
    final setHeader = await openForm(
      context,
      'Baris judul kolom',
      [
        Field(
          'header',
          'Pilih baris judul',
          kind: FieldKind.choice,
          initial: '$header',
          options: headingOptions,
        ),
      ],
      (values) async => header = int.parse(values['header']),
      button: 'Lanjut',
    );
    if (!mounted || !setHeader) return;
    final labels = tab.headers(header);
    final options = {
      '': 'Lewati kolom ini',
      for (var i = 0; i < labels.length; i++)
        '$i': '${i + 1}. ${labels[i].isEmpty ? '(tanpa judul)' : labels[i]}',
    };
    final initial = header == headerFor(tab, type)
        ? mappingFor(tab, type)
        : tab.mapping(type, header);
    final chosen = <String, int>{};
    final saved = await openForm(
      context,
      'Cocokkan kolom · ${tab.name}',
      [
        for (final field in importColumns(type))
          Field(
            field.key,
            field.label,
            kind: FieldKind.choice,
            required: field.key == 'name',
            initial: initial[field.key]?.toString() ?? '',
            options: options,
          ),
      ],
      (values) async {
        chosen
          ..clear()
          ..addEntries([
            for (final column in importColumns(type))
              if (values[column.key].isNotEmpty)
                MapEntry(column.key, int.parse(values[column.key])),
          ]);
        if (chosen.values.toSet().length != chosen.length) {
          throw const KosmanError(
            'Satu kolom Excel hanya dapat dipakai untuk satu isian.',
          );
        }
      },
      button: 'Periksa ulang',
    );
    if (!mounted || !saved) return;
    await run((s) async {
      headers[tab.name] = header;
      mappings[tab.name] = chosen;
      resetRows();
      await review(s);
    });
  }

  Future<void> correct(ImportInput row) async {
    final fields = importColumns(row.kind);
    ImportInput? edited;
    final saved = await openForm(
      context,
      row.location,
      [
        for (final field in fields)
          Field(
            field.key,
            field.label,
            required: field.key == 'name',
            initial: row.formulas.contains(field.key)
                ? ''
                : row.value(field.key),
          ),
      ],
      (v) async {
        edited = ImportInput(row.sheet, row.number, row.kind, {
          for (final field in fields) field.key: v[field.key],
        });
      },
      button: 'Periksa ulang',
    );
    if (!mounted || !saved || edited == null) return;
    await run((s) async {
      adjusted[row.id] = edited!;
      skipped.remove(row.id);
      await review(s);
    });
  }

  Future<void> save() async {
    final invalid = results
        .where((r) => r.disposition == ImportDisposition.issue)
        .length;
    final ready = results
        .where((r) => r.disposition == ImportDisposition.ready)
        .length;
    if (ready == 0) return;
    if (!await confirm(
      context,
      'Simpan $ready baris?',
      invalid == 0
          ? 'Semua baris siap akan disimpan sekaligus.'
          : '$invalid baris masih perlu diperbaiki. Simpan hanya baris yang siap?',
      'Simpan $ready baris',
    )) {
      return;
    }
    if (!mounted) return;
    await run((s) async {
      final outcomes = await s.store.processImport(
        batch(),
        property: widget.property,
        skipped: skipped,
        reuse: reuse,
        allowNewProperties: newProperties,
        preview: false,
        onlyValid: invalid > 0,
      );
      final problems = outcomes
          .where((r) => r.disposition == ImportDisposition.issue)
          .length;
      final rolledBack = invalid == 0 && problems > 0;
      final count = rolledBack
          ? 0
          : outcomes
                .where((r) => r.disposition == ImportDisposition.ready)
                .length;
      if (count > 0) s.changed();
      if (!mounted) return;
      setState(() {
        results = outcomes;
        completed = !rolledBack;
        if (!rolledBack) {
          summary = '$count baris tersimpan. $problems baris perlu diperbaiki.';
        } else {
          error =
              'Data berubah setelah pratinjau. Cek baris bermasalah. Belum ada data yang disimpan.';
        }
      });
    }, clear: false);
  }

  Future<void> exportIssues() async {
    final troubled = results
        .where((r) => r.disposition == ImportDisposition.issue)
        .toList();
    if (troubled.isEmpty) return;
    final excel = Excel.createExcel();
    for (final type in ImportKind.values) {
      final rows = troubled.where((r) => r.row.kind == type).toList();
      if (rows.isEmpty) continue;
      final sheet = excel[type == ImportKind.rooms ? 'Kamar' : 'Penghuni'];
      final columns = importColumns(type);
      sheet.appendRow([
        ...columns.map((field) => TextCellValue(field.label)),
        TextCellValue('Baris sumber'),
        TextCellValue('Alasan'),
      ]);
      for (final item in rows) {
        sheet.appendRow([
          for (final field in columns) TextCellValue(item.row.value(field.key)),
          TextCellValue(item.row.location),
          TextCellValue(item.message),
        ]);
      }
    }
    excel.delete('Sheet1');
    await saveFile(
      'Kosman-Baris-Perlu-Diperbaiki.xlsx',
      Uint8List.fromList(excel.encode()!),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = results
        .where((r) => r.disposition == ImportDisposition.ready)
        .length;
    final invalid = results
        .where((r) => r.disposition == ImportDisposition.issue)
        .length;
    final omitted = results
        .where((r) => r.disposition == ImportDisposition.skipped)
        .length;
    final ordered = [
      ...results.where((r) => r.disposition == ImportDisposition.issue),
      if (!issuesOnly)
        ...results.where((r) => r.disposition != ImportDisposition.issue),
    ];
    final title = kind == ImportKind.rooms
        ? 'Impor kamar'
        : 'Impor penghuni & sewa';
    return AssistantScaffold(
      assistantEnabled: !busy,
      appBar: AppBar(title: Text(title)),
      bottomNavigationBar: results.isEmpty
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: FilledButton(
                onPressed: busy
                    ? null
                    : completed
                    ? () => Navigator.pop(context)
                    : ready > 0
                    ? save
                    : null,
                child: Text(
                  completed
                      ? 'Selesai'
                      : invalid > 0
                      ? 'Simpan $ready baris siap'
                      : 'Simpan $ready baris',
                ),
              ),
            ),
      body: PageList([
        Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                kind == ImportKind.rooms
                    ? 'Tambah kamar sekaligus'
                    : 'Tambahkan profil atau pindahkan data sewa',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                kind == ImportKind.rooms
                    ? 'Isi nama kamar dan minimal satu tarif.'
                    : 'Nama saja boleh. Isi kamar, tanggal, dan nominal jika ingin membuat sewa serta mencatat pembayaran.',
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.icon(
                    onPressed: busy ? null : pick,
                    icon: const Icon(Icons.upload_file_outlined),
                    label: const Text('Pilih Excel'),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => run((_) async {
                            await saveFile(
                              kind == ImportKind.rooms
                                  ? 'Template-Kamar-Kosman.xlsx'
                                  : 'Template-Penghuni-dan-Sewa-Kosman.xlsx',
                              importTemplate(
                                kind,
                                migration: kind == ImportKind.tenants,
                              ),
                            );
                          }, clear: false),
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Templat'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (busy) const LinearProgressIndicator(),
        if (filename != null)
          Text(filename!, style: const TextStyle(color: subdued)),
        if (sheet != null && !completed) ...[
          if (unmappedHeaders(sheet!, kind).isNotEmpty)
            Text(
              'Kolom belum dipakai: ${unmappedHeaders(sheet!, kind).join(', ')}.',
              style: const TextStyle(color: subdued),
            ),

          if (sheets.length > 1)
            DropdownButtonFormField<String>(
              value: sheet!.name,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Tab data utama'),
              items: [
                for (final tab in sheets)
                  DropdownMenuItem(value: tab.name, child: Text(tab.name)),
              ],
              onChanged: busy
                  ? null
                  : (name) => run((s) async {
                      sheet = sheets.firstWhere((tab) => tab.name == name);
                      resetRows();
                      await review(s);
                    }),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : () => mapColumns(sheet!, kind),
                icon: const Icon(Icons.tune_outlined),
                label: const Text('Cocokkan kolom'),
              ),
              if (importRooms && roomSheet != null && roomSheet != sheet)
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => mapColumns(roomSheet!, ImportKind.rooms),
                  child: const Text('Cocokkan kolom kamar'),
                ),
            ],
          ),
          if (kind == ImportKind.tenants &&
              roomSheet != null &&
              roomSheet != sheet) ...[
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: importRooms,
              title: const Text('Sertakan data dari tab Kamar'),
              onChanged: busy
                  ? null
                  : (value) => run((s) async {
                      importRooms = value ?? false;
                      await review(s);
                    }),
            ),
            if (importRooms)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: newProperties,
                title: const Text('Buat properti baru dari tab Kamar'),
                onChanged: busy
                    ? null
                    : (value) => run((s) async {
                        newProperties = value ?? false;
                        await review(s);
                      }),
              ),
          ],
        ],
        if (error != null)
          Surface(
            child: Text(error!, style: const TextStyle(color: danger)),
          ),
        if (summary != null)
          Surface(
            child: Text(
              summary!,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        if (results.isNotEmpty) ...[
          Section(completed ? 'Hasil impor' : 'Pratinjau'),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Status('$ready ${completed ? 'tersimpan' : 'siap'}'),
              Status('$invalid perlu dicek', color: warning),
              Status('$omitted dilewati', color: subdued),
            ],
          ),
          if (invalid > 0)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilterChip(
                  label: const Text('Hanya masalah'),
                  selected: issuesOnly,
                  onSelected: (active) => setState(() {
                    issuesOnly = active;
                    visibleCount = 35;
                  }),
                ),
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => run((_) => exportIssues(), clear: false),
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Unduh baris bermasalah'),
                ),
              ],
            ),
          for (final outcome in ordered.take(visibleCount)) rowCard(outcome),
          if (ordered.length > visibleCount)
            OutlinedButton(
              onPressed: () => setState(() => visibleCount += 35),
              child: const Text('Tampilkan lebih banyak'),
            ),
        ],
      ]),
    );
  }

  Widget rowCard(ImportOutcome outcome) {
    final row = outcome.row;
    final issue = outcome.disposition == ImportDisposition.issue;
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${row.location} · ${row.value('name').isEmpty ? 'Tanpa nama' : row.value('name')}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            outcome.message,
            style: TextStyle(color: issue ? danger : subdued),
          ),
          if (!completed)
            Wrap(
              spacing: 6,
              children: [
                TextButton(
                  onPressed: busy ? null : () => correct(row),
                  child: const Text('Edit baris'),
                ),
                if (outcome.reusableTenant)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => run((s) async {
                            reuse.add(row.id);
                            await review(s);
                          }),
                    child: const Text('Pakai penghuni lama'),
                  ),
                if (outcome.disposition != ImportDisposition.skipped)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => run((s) async {
                            skipped.add(row.id);
                            await review(s);
                          }),
                    child: const Text('Lewati'),
                  ),
                if (skipped.contains(row.id))
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => run((s) async {
                            skipped.remove(row.id);
                            await review(s);
                          }),
                    child: const Text('Sertakan lagi'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
