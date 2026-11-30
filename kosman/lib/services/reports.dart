import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pdf;

import '../data/models.dart';

class Report {
  const Report(this.title, this.subtitle, this.headers, this.rows);
  final String title;
  final String subtitle;
  final List<String> headers;
  final List<List<Object>> rows;

  String display(Object value) =>
      value is int ? rupiah(value) : value.toString();

  Future<Uint8List> asPdf() async {
    final regular = pdf.Font.ttf(
      await rootBundle.load('assets/fonts/Inter-Regular.ttf'),
    );
    final bold = pdf.Font.ttf(
      await rootBundle.load('assets/fonts/Inter-Bold.ttf'),
    );
    final document = pdf.Document(
      title: title,
      author: 'Kosman',
      theme: pdf.ThemeData.withFont(base: regular, bold: bold),
    );
    document.addPage(
      pdf.MultiPage(
        maxPages: 300,
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pdf.Text(
            title,
            style: pdf.TextStyle(
              fontSize: 23,
              fontWeight: pdf.FontWeight.bold,
              color: PdfColor.fromHex('#244A3C'),
            ),
          ),
          pdf.SizedBox(height: 8),
          pdf.Text(subtitle),
          pdf.SizedBox(height: 18),
          pdf.TableHelper.fromTextArray(
            headers: headers,
            data: rows.map((row) => row.map(display).toList()).toList(),
            headerStyle: pdf.TextStyle(
              color: PdfColors.white,
              fontWeight: pdf.FontWeight.bold,
            ),
            headerDecoration: pdf.BoxDecoration(
              color: PdfColor.fromHex('#244A3C'),
            ),
            cellStyle: const pdf.TextStyle(fontSize: 9),
            oddRowDecoration: const pdf.BoxDecoration(color: PdfColors.grey100),
          ),
        ],
        footer: (context) => pdf.Align(
          alignment: pdf.Alignment.centerRight,
          child: pdf.Text('Kosman  |  ${context.pageNumber}'),
        ),
      ),
    );
    return document.save();
  }

  Uint8List asExcel() {
    final excel = Excel.createExcel();
    final sheet = excel['Laporan'];
    excel.delete('Sheet1');
    sheet.appendRow([TextCellValue(title)]);
    sheet.appendRow([TextCellValue(subtitle)]);
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    for (final row in rows) {
      sheet.appendRow(
        row
            .map<CellValue>(
              (value) => value is int
                  ? IntCellValue(value)
                  : TextCellValue(value.toString()),
            )
            .toList(),
      );
    }
    return Uint8List.fromList(excel.encode()!);
  }
}
