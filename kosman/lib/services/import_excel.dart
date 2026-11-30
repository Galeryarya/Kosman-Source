import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:xml/xml.dart';

import '../data/models.dart';

enum ImportKind { rooms, tenants }

typedef ImportColumn = ({String key, String label, List<String> aliases});

const _roomColumns = <ImportColumn>[
  (
    key: 'name',
    label: 'Nama kamar',
    aliases: ['Kamar', 'Nomor kamar', 'No kamar'],
  ),
  (
    key: 'rate',
    label: 'Tarif bulanan',
    aliases: ['Tarif per bulan', 'Harga bulanan', 'Harga sewa bulanan'],
  ),
  (key: 'notes', label: 'Catatan', aliases: ['Keterangan', 'Fasilitas']),
  (
    key: 'daily_rate',
    label: 'Tarif harian',
    aliases: ['Tarif per hari', 'Harga harian'],
  ),
  (
    key: 'weekly_rate',
    label: 'Tarif mingguan',
    aliases: ['Tarif per minggu', 'Harga mingguan'],
  ),
  (
    key: 'property',
    label: 'Properti',
    aliases: ['Nama properti', 'Nama kos', 'Kode properti'],
  ),
];

const _tenantColumns = <ImportColumn>[
  (
    key: 'name',
    label: 'Nama penghuni',
    aliases: ['Nama', 'Nama lengkap', 'Penghuni'],
  ),
  (
    key: 'phone',
    label: 'Nomor WhatsApp',
    aliases: [
      'WA',
      'WhatsApp',
      'Nomor WA',
      'No WA',
      'No HP',
      'Nomor HP',
      'Telepon',
    ],
  ),
  (
    key: 'identity',
    label: 'Nomor identitas',
    aliases: ['KTP', 'NIK', 'Nomor KTP'],
  ),
  (key: 'emergency', label: 'Kontak darurat', aliases: ['Nomor darurat']),
  (key: 'notes', label: 'Catatan', aliases: ['Keterangan']),
  (
    key: 'property',
    label: 'Properti',
    aliases: ['Nama properti', 'Nama kos', 'Kode properti'],
  ),
  (
    key: 'room',
    label: 'Nomor kamar',
    aliases: ['Kamar', 'Nama kamar', 'No kamar', 'Kode kamar'],
  ),
  (
    key: 'start',
    label: 'Tanggal masuk',
    aliases: [
      'Awal sewa',
      'Tanggal mulai',
      'Mulai sewa',
      'Check in',
      'Awal periode',
    ],
  ),
  (
    key: 'end',
    label: 'Hari terakhir sewa',
    aliases: [
      'Akhir sewa',
      'Tanggal akhir',
      'Tanggal selesai',
      'Akhir periode',
      'Tanggal keluar',
    ],
  ),
  (
    key: 'unit',
    label: 'Jenis sewa',
    aliases: ['Jenis tarif', 'Tipe sewa', 'Satuan', 'Skema sewa'],
  ),
  (
    key: 'duration',
    label: 'Durasi',
    aliases: ['Lama sewa', 'Jumlah hari', 'Jumlah minggu', 'Jumlah bulan'],
  ),
  (
    key: 'rate',
    label: 'Tarif sewa',
    aliases: ['Tarif per satuan', 'Tarif', 'Harga per satuan'],
  ),
  (
    key: 'total',
    label: 'Total tagihan',
    aliases: ['Total harga', 'Jumlah tagihan', 'Nominal tagihan'],
  ),
  (
    key: 'first_end',
    label: 'Akhir tagihan pertama',
    aliases: ['Tanggal akhir tagihan', 'Akhir periode tagihan'],
  ),
  (key: 'due', label: 'Jatuh tempo', aliases: ['Tanggal jatuh tempo', 'Tempo']),
  (
    key: 'received',
    label: 'Uang masuk',
    aliases: [
      'Uang diterima',
      'Nominal diterima',
      'Sudah dibayar',
      'Pembayaran',
    ],
  ),
  (
    key: 'paid_date',
    label: 'Tanggal bayar',
    aliases: ['Tanggal pembayaran', 'Tanggal uang masuk'],
  ),
  (
    key: 'method',
    label: 'Metode bayar',
    aliases: ['Metode pembayaran', 'Cara bayar'],
  ),
  (key: 'deposit', label: 'Deposit', aliases: ['Titipan', 'Uang jaminan']),
  (
    key: 'deposit_date',
    label: 'Tanggal deposit',
    aliases: ['Tanggal terima deposit'],
  ),
  (
    key: 'code',
    label: 'Kode impor',
    aliases: ['ID impor', 'Kode baris', 'Referensi'],
  ),
];

List<ImportColumn> importColumns(ImportKind kind) =>
    kind == ImportKind.rooms ? _roomColumns : _tenantColumns;

List<String> importHeaders(ImportKind kind) =>
    importColumns(kind).map((column) => column.label).toList();

Uint8List importTemplate(ImportKind kind, {bool migration = false}) {
  final workbook = Excel.createExcel();
  final name = kind == ImportKind.rooms ? 'Kamar' : 'Penghuni';
  workbook[name].appendRow(importHeaders(kind).map(TextCellValue.new).toList());
  if (migration && kind == ImportKind.tenants) {
    workbook['Kamar'].appendRow(
      importHeaders(ImportKind.rooms).map(TextCellValue.new).toList(),
    );
  }
  workbook.setDefaultSheet(name);
  workbook.delete('Sheet1');
  return Uint8List.fromList(workbook.encode()!);
}

String importKey(String value) =>
    value.toLowerCase().trim().replaceAll(RegExp(r'[^a-z0-9]+'), '');

String importColumnLabel(ImportKind kind, String key) =>
    importColumns(kind).where((c) => c.key == key).firstOrNull?.label ?? key;

class ImportInput {
  ImportInput(
    this.sheet,
    this.number,
    this.kind,
    this.values, [
    this.formulas = const {},
  ]);
  final String sheet;
  final int number;
  final ImportKind kind;
  final Map<String, String> values;
  final Set<String> formulas;
  String get id => '$sheet:$number';
  String get location => '$sheet · Baris $number';
  String value(String key) => values[key]?.trim() ?? '';
}

class ImportSheet {
  const ImportSheet(this.name, this.rows);
  final String name;
  final List<List<Data?>> rows;

  Map<String, int> mapping(ImportKind kind, int header) {
    final cells = rows[header];
    final result = <String, int>{};
    for (final field in importColumns(kind)) {
      final keys = {importKey(field.label), ...field.aliases.map(importKey)};
      final matching = <int>[
        for (var i = 0; i < cells.length; i++)
          if (keys.contains(importKey(_cell(cells[i])))) i,
      ];
      if (matching.length == 1) result[field.key] = matching.single;
    }
    return result;
  }

  int headerIndex(ImportKind kind) {
    var best = 0;
    var index = 0;
    for (var i = 0; i < rows.length && i < 20; i++) {
      final fields = mapping(kind, i);
      final score = fields.length + (fields.containsKey('name') ? 100 : 0);
      if (score > best) {
        best = score;
        index = i;
      }
    }
    return index;
  }

  List<String> headers(int header) => rows[header].map(_cell).toList();

  List<ImportInput> inputs(
    ImportKind kind,
    int header,
    Map<String, int> mapping,
  ) {
    if (!mapping.containsKey('name')) {
      throw KosmanError(
        'Cocokkan kolom ${importColumnLabel(kind, 'name')} di tab $name.',
      );
    }
    final list = <ImportInput>[];
    for (var i = header + 1; i < rows.length; i++) {
      final row = rows[i];
      Data? dataAt(int index) => index < row.length ? row[index] : null;
      final values = {
        for (final column in mapping.entries)
          column.key: _cell(dataAt(column.value)),
      };
      if (!row.any((cell) => _cell(cell).isNotEmpty)) continue;
      list.add(
        ImportInput(name, i + 1, kind, values, {
          for (final column in mapping.entries)
            if (dataAt(column.value)?.value is FormulaCellValue) column.key,
        }),
      );
      if (list.length > 500) {
        throw KosmanError(
          'Maksimal 500 baris per tab. Tab $name melebihi batas.',
        );
      }
    }
    return list;
  }
}

String _cell(Data? cell) {
  final value = cell?.value;
  return switch (value) {
    null => '',
    DateCellValue() => day(value.asDateTimeLocal()),
    DateTimeCellValue() => day(value.asDateTimeLocal()),
    DoubleCellValue()
        when value.value.isFinite &&
            value.value == value.value.truncateToDouble() =>
      value.value.toInt().toString(),
    _ => value.toString().trim(),
  };
}

List<ImportSheet> readImportWorkbook(Uint8List bytes) {
  try {
    final workbook = Excel.decodeBytes(_compatibleWorkbook(bytes));
    final sheets = [
      for (final entry in workbook.tables.entries)
        if (entry.value.rows.any((r) => r.any((c) => _cell(c).isNotEmpty)))
          ImportSheet(entry.key, entry.value.rows),
    ];
    if (sheets.isEmpty) throw const KosmanError('File Excel kosong.');
    return sheets;
  } on KosmanError {
    rethrow;
  } catch (_) {
    throw const KosmanError(
      'File tidak dapat dibaca. Pilih .xlsx yang bisa dibuka di Excel.',
    );
  }
}

Uint8List _compatibleWorkbook(Uint8List bytes) {
  final original = ZipDecoder().decodeBytes(bytes);
  final updated = Archive();
  var changed = false;
  var uncompressed = 0;
  for (final file in original.files) {
    uncompressed += file.size;
    if (uncompressed > 40 * 1024 * 1024) {
      throw const KosmanError(
        'Isi file Excel terlalu besar. Pisahkan menjadi beberapa file.',
      );
    }
  }
  for (final file in original.files) {
    final relationships = file.name == 'xl/_rels/workbook.xml.rels';
    final worksheet =
        file.name.startsWith('xl/worksheets/') &&
        file.name.endsWith('.xml') &&
        !file.name.contains('/_rels/');
    final workbookPart = const [
      'xl/workbook.xml',
      'xl/styles.xml',
      'xl/sharedStrings.xml',
    ].contains(file.name);
    if (!relationships && !worksheet && !workbookPart) {
      updated.addFile(file);
      continue;
    }
    var document = XmlDocument.parse(utf8.decode(file.content as List<int>));
    const worksheetNamespace =
        'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
    const relationNamespace =
        'http://schemas.openxmlformats.org/package/2006/relationships';
    final namespace = relationships ? relationNamespace : worksheetNamespace;
    final prefixed = document.descendants.whereType<XmlElement>().any(
      (element) =>
          element.name.prefix != null && element.name.namespaceUri == namespace,
    );
    if (prefixed) {
      XmlNode copy(XmlNode node, {bool root = false}) {
        if (node is! XmlElement) return node.copy();
        final local = node.name.namespaceUri == namespace;
        return XmlElement(
          local ? XmlName(node.name.local) : node.name.copy(),
          [
            ...node.attributes.map((attribute) => attribute.copy()),
            if (root && local && node.getAttribute('xmlns') == null)
              XmlAttribute(XmlName('xmlns'), namespace),
          ],
          node.children.map((child) => copy(child)),
          node.isSelfClosing,
        );
      }

      document = XmlDocument(
        document.children.map((node) => copy(node, root: node is XmlElement)),
      );
    }
    var fixedSheet = prefixed;
    for (final cell in document.descendants.whereType<XmlElement>().toList()) {
      if (relationships) {
        // The reader prefixes workbook-relative paths with xl/, while some
        // exporters store valid package-absolute targets such as /xl/styles.xml.
        final target = cell.getAttribute('Target');
        if (cell.name.local == 'Relationship' &&
            target != null &&
            target.startsWith('/xl/') &&
            cell.getAttribute('TargetMode') != 'External') {
          cell.setAttribute('Target', target.substring('/xl/'.length));
          fixedSheet = true;
        }
        continue;
      }
      if (!worksheet ||
          cell.name.local != 'c' ||
          cell.getAttribute('t') != 'str' ||
          cell.childElements.any((node) => node.name.local == 'f')) {
        continue;
      }
      final val = cell.childElements
          .where((node) => node.name.local == 'v')
          .firstOrNull;
      if (val == null) {
        cell.removeAttribute('t');
      } else {
        final xmlPrefix = cell.name.prefix;
        cell.setAttribute('t', 'inlineStr');
        cell.children.remove(val);
        cell.children.add(
          XmlElement(XmlName('is', xmlPrefix), [], [
            XmlElement(XmlName('t', xmlPrefix), [], [XmlText(val.innerText)]),
          ]),
        );
      }
      fixedSheet = true;
    }
    if (fixedSheet) {
      final content = utf8.encode(document.toXmlString());
      updated.addFile(ArchiveFile(file.name, content.length, content));
      changed = true;
    } else {
      updated.addFile(file);
    }
  }
  return changed ? Uint8List.fromList(ZipEncoder().encode(updated)!) : bytes;
}

// Kept for legacy callers that expect profile-only or room-only normalized rows.
List<Record> parseImport(Uint8List bytes, ImportKind kind) {
  final sheets = readImportWorkbook(bytes);
  final preferred = kind == ImportKind.rooms ? 'kamar' : 'penghuni';
  final sheet =
      sheets.where((s) => importKey(s.name) == preferred).firstOrNull ??
      sheets.first;
  final header = sheet.headerIndex(kind);
  final rows = sheet.inputs(kind, header, sheet.mapping(kind, header));
  if (rows.isEmpty) throw const KosmanError('Belum ada baris yang diisi.');
  return [
    for (final row in rows)
      () {
        if (row.formulas.isNotEmpty) {
          throw KosmanError(
            '${row.location}: ${importColumnLabel(kind, row.formulas.first)} masih berupa formula.',
          );
        }
        if (row.value('name').isEmpty) {
          throw KosmanError('${row.location}: Nama wajib diisi.');
        }
        if (kind == ImportKind.rooms) {
          return {
            'name': row.value('name'),
            'rate': parseImportMoney(row.value('rate'), 'Tarif bulanan'),
            'daily_rate': parseImportMoney(
              row.value('daily_rate'),
              'Tarif harian',
            ),
            'weekly_rate': parseImportMoney(
              row.value('weekly_rate'),
              'Tarif mingguan',
            ),
            'notes': row.value('notes'),
          };
        }
        return {...row.values};
      }(),
  ];
}

int parseImportMoney(String input, String label) {
  final raw = input
      .trim()
      .replaceFirst(RegExp(r'^rp\.?\s*', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s+'), '');
  if (raw.isEmpty) return 0;
  final digits = switch (raw) {
    _ when RegExp(r'^\d+$').hasMatch(raw) => raw,
    _ when RegExp(r'^\d{1,3}(\.\d{3})+(,0{1,2})?$').hasMatch(raw) =>
      raw.split(',').first.replaceAll('.', ''),
    _ when RegExp(r'^\d{1,3}(,\d{3})+(\.0{1,2})?$').hasMatch(raw) =>
      raw.split('.').first.replaceAll(',', ''),
    _ when RegExp(r'^\d+[.,]0{1,2}$').hasMatch(raw) =>
      raw.split(RegExp(r'[.,]')).first,
    _ => '',
  };
  final amount = int.tryParse(digits);
  if (amount == null || amount > 999999999999) {
    throw KosmanError('$label: gunakan nominal Rupiah bulat.');
  }
  return amount;
}

String parseImportDate(String input, String label) {
  final raw = input.trim();
  if (raw.isEmpty || validDay(raw)) return raw;
  final parts = RegExp(
    r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$',
  ).firstMatch(raw);
  if (parts != null) {
    final value =
        '${parts[3]}-${parts[2]!.padLeft(2, '0')}-${parts[1]!.padLeft(2, '0')}';
    if (validDay(value)) return value;
  }
  throw KosmanError('$label: gunakan YYYY-MM-DD atau DD/MM/YYYY.');
}
