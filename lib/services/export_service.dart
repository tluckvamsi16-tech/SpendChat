import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/utils/money.dart';
import '../domain/entities/category.dart';
import '../domain/entities/credit_card.dart';
import '../domain/entities/transaction_entry.dart';
import '../domain/entities/txn_type.dart';
import '../domain/services/reports_engine.dart';

/// CSV and Excel-compatible exports, generated locally without packages.
class ExportService {
  ExportService({Future<Directory> Function()? baseDir})
      : _baseDir = baseDir ?? getTemporaryDirectory;

  final Future<Directory> Function() _baseDir;
  static final _date = DateFormat('yyyy-MM-dd');
  static final _dateTime = DateFormat('yyyy-MM-dd HH:mm');

  static const _headers = [
    'Date', 'Type', 'Category', 'Amount', 'Payment Method', 'Card', 'Note', 'Merchant', 'Source',
  ];

  List<String> _row(TransactionEntry t, Map<int, CreditCard> cards) => [
        _dateTime.format(t.date),
        t.type.label,
        Categories.byKey(t.categoryKey).label,
        Money.plain(t.amountMinor),
        t.paymentMethod.label,
        t.cardId == null ? '' : (cards[t.cardId]?.displayName ?? ''),
        t.note ?? '',
        t.merchant ?? '',
        t.source.name,
      ];

  /// Pure function, unit-testable.
  String buildCsv(List<TransactionEntry> txns, Map<int, CreditCard> cards) {
    final b = StringBuffer()..writeln(_headers.map(_csvCell).join(','));
    for (final t in txns) {
      b.writeln(_row(t, cards).map(_csvCell).join(','));
    }
    return b.toString();
  }

  static String _csvCell(String v) {
    // Neutralise spreadsheet formula injection.
    var s = v;
    if (s.isNotEmpty && '=+-@'.contains(s[0]) && double.tryParse(s) == null) s = "'$s";
    if (s.contains(',') || s.contains('"') || s.contains('\n') || s.contains('\r')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  Future<File> exportCsv(List<TransactionEntry> txns, Map<int, CreditCard> cards) async {
    final file = await _file('csv');
    // UTF-8 BOM so Excel shows ₹ and other characters correctly.
    await file.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(buildCsv(txns, cards))], flush: true);
    return file;
  }

  /// Excel 2003 XML Spreadsheet (SpreadsheetML). Opens natively in Excel,
  /// LibreOffice and Google Sheets, with typed numbers and two sheets.
  String buildSpreadsheetXml(List<TransactionEntry> txns, Map<int, CreditCard> cards) {
    final b = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<?mso-application progid="Excel.Sheet"?>')
      ..writeln('<Workbook xmlns="urn:schemas-microsoft-com:office:spreadsheet" '
          'xmlns:ss="urn:schemas-microsoft-com:office:spreadsheet">')
      ..writeln('<Styles>'
          '<Style ss:ID="h"><Font ss:Bold="1"/><Interior ss:Color="#E5E7EB" ss:Pattern="Solid"/></Style>'
          '<Style ss:ID="d"><NumberFormat ss:Format="yyyy-mm-dd hh:mm"/></Style>'
          '<Style ss:ID="m"><NumberFormat ss:Format="#,##0.00"/></Style>'
          '</Styles>');

    // Sheet 1: transactions
    b.writeln('<Worksheet ss:Name="Transactions"><Table>');
    b.writeln('<Row>${_headers.map((h) => _cell(h, style: 'h')).join()}</Row>');
    for (final t in txns) {
      final r = _row(t, cards);
      b.writeln('<Row>'
          '${_dateCell(t.date)}'
          '${_cell(r[1])}${_cell(r[2])}'
          '${_numCell(t.amountMinor / 100)}'
          '${r.sublist(4).map(_cell).join()}'
          '</Row>');
    }
    b.writeln('</Table></Worksheet>');

    // Sheet 2: category summary
    b.writeln('<Worksheet ss:Name="Summary"><Table>');
    b.writeln('<Row>${_cell('Type', style: 'h')}${_cell('Category', style: 'h')}'
        '${_cell('Amount', style: 'h')}${_cell('Transactions', style: 'h')}${_cell('Share %', style: 'h')}</Row>');
    for (final type in TxnType.values) {
      for (final c in ReportsEngine.byCategory(txns, type)) {
        b.writeln('<Row>${_cell(type.label)}${_cell(Categories.byKey(c.categoryKey).label)}'
            '${_numCell(c.amountMinor / 100)}${_numCell(c.count.toDouble(), money: false)}'
            '${_numCell((c.share * 1000).round() / 10, money: false)}</Row>');
      }
    }
    final s = ReportsEngine.summarize(txns);
    b.writeln('<Row/>');
    b.writeln('<Row>${_cell('Total income', style: 'h')}${_cell('')}${_numCell(s.incomeMinor / 100)}</Row>');
    b.writeln('<Row>${_cell('Total expenses', style: 'h')}${_cell('')}${_numCell(s.expenseMinor / 100)}</Row>');
    b.writeln('<Row>${_cell('Net savings', style: 'h')}${_cell('')}${_numCell(s.netMinor / 100)}</Row>');
    b.writeln('</Table></Worksheet></Workbook>');
    return b.toString();
  }

  Future<File> exportExcel(List<TransactionEntry> txns, Map<int, CreditCard> cards) async {
    final file = await _file('xls');
    await file.writeAsString(buildSpreadsheetXml(txns, cards), flush: true);
    return file;
  }

  Future<File> _file(String ext) async {
    final dir = Directory(p.join((await _baseDir()).path, 'exports'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return File(p.join(dir.path, 'SpendChat_${_date.format(DateTime.now())}.$ext'));
  }

  static String _esc(String v) => v
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _cell(String v, {String? style}) =>
      '<Cell${style == null ? '' : ' ss:StyleID="$style"'}><Data ss:Type="String">${_esc(v)}</Data></Cell>';

  static String _numCell(double v, {bool money = true}) =>
      '<Cell${money ? ' ss:StyleID="m"' : ''}><Data ss:Type="Number">$v</Data></Cell>';

  static String _dateCell(DateTime d) =>
      '<Cell ss:StyleID="d"><Data ss:Type="DateTime">${DateFormat("yyyy-MM-dd'T'HH:mm:ss").format(d)}.000</Data></Cell>';
}
