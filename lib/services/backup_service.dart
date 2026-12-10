import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../core/errors/app_exception.dart';
import '../data/database/schema.dart';
import '../domain/entities/misc_entities.dart';

class RestoreSummary {
  const RestoreSummary(this.rowsByTable, this.exportedAt);
  final Map<String, int> rowsByTable;
  final DateTime? exportedAt;
  int get transactions => rowsByTable[Schema.tTxns] ?? 0;
}

/// Local JSON backups. No cloud involved: the user decides where the file
/// goes (share sheet -> Drive/Files/USB, or keep in app storage).
class BackupService {
  BackupService(this._db, {Future<Directory> Function()? baseDir})
      : _baseDir = baseDir ?? getApplicationDocumentsDirectory;

  final Database _db;
  final Future<Directory> Function() _baseDir;

  static const _format = 'spendchat-backup';

  Future<Directory> _backupDir() async {
    final dir = Directory(p.join((await _baseDir()).path, 'backups'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Map<String, Object?>> exportMap() async {
    final tables = <String, Object?>{};
    for (final t in Schema.tablesInOrder) {
      var rows = await _db.query(t);
      if (t == Schema.tSettings) {
        rows = rows.where((r) => !AppSettings.deviceOnlyKeys.contains(r['key'])).toList();
      }
      tables[t] = rows;
    }
    return {
      'format': _format,
      'schemaVersion': Schema.version,
      'exportedAt': DateTime.now().toIso8601String(),
      'tables': tables,
    };
  }

  Future<File> createBackup() async {
    final data = await exportMap();
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final name =
        'SpendChat_backup_${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}.json';
    final file = File(p.join((await _backupDir()).path, name));
    await file.writeAsString(jsonEncode(data), flush: true);
    return file;
  }

  Future<List<File>> listBackups() async {
    final dir = await _backupDir();
    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.json'))
        .cast<File>()
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  /// Replaces all data with the backup content in a single transaction.
  /// If anything fails, the existing data is left untouched.
  Future<RestoreSummary> restoreFromFile(File file) async {
    final String raw;
    try {
      raw = await file.readAsString();
    } catch (e) {
      throw BackupException('Could not read the backup file.', e);
    }
    return restoreFromJson(raw);
  }

  Future<RestoreSummary> restoreFromJson(String raw) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (e) {
      throw BackupException('This file is not a valid SpendChat backup.', e);
    }
    if (decoded is! Map || decoded['format'] != _format) {
      throw const BackupException('This file is not a valid SpendChat backup.');
    }
    final version = (decoded['schemaVersion'] as num?)?.toInt() ?? 0;
    if (version > Schema.version) {
      throw const BackupException('This backup was made by a newer app version. Please update the app.');
    }
    final tables = decoded['tables'];
    if (tables is! Map) throw const BackupException('Backup is missing data.');

    final counts = <String, int>{};
    await _db.transaction((txn) async {
      for (final t in Schema.tablesInOrder.reversed) {
        if (t == Schema.tSettings) {
          final keep = AppSettings.deviceOnlyKeys.map((_) => '?').join(',');
          await txn.delete(t, where: 'key NOT IN ($keep)', whereArgs: AppSettings.deviceOnlyKeys.toList());
        } else {
          await txn.delete(t);
        }
      }
      for (final t in Schema.tablesInOrder) {
        final rows = tables[t];
        if (rows is! List) continue;
        final batch = txn.batch();
        var n = 0;
        for (final row in rows) {
          if (row is! Map) continue;
          final values = row.map((k, v) => MapEntry(k.toString(), v));
          if (t == Schema.tSettings && AppSettings.deviceOnlyKeys.contains(values['key'])) continue;
          batch.insert(t, values, conflictAlgorithm: ConflictAlgorithm.replace);
          n++;
        }
        await batch.commit(noResult: true);
        counts[t] = n;
      }
    });
    return RestoreSummary(counts, DateTime.tryParse(decoded['exportedAt']?.toString() ?? ''));
  }
}
