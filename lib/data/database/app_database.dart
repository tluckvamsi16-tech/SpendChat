import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'schema.dart';

/// Owns the single SQLite connection for the app.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const fileName = 'spendchat.db';

  /// Opens (and creates / migrates) the database.
  /// Tests pass `databaseFactoryFfi` and `inMemoryDatabasePath`.
  static Future<AppDatabase> open({String? path, DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: Schema.version,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          final batch = db.batch();
          for (final sql in Schema.create) {
            batch.execute(sql);
          }
          await batch.commit(noResult: true);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          for (var v = oldVersion + 1; v <= newVersion; v++) {
            final steps = Schema.migrations[v] ?? const <String>[];
            for (final sql in steps) {
              await db.execute(sql);
            }
          }
        },
      ),
    );
    return AppDatabase._(db);
  }

  Future<void> close() => db.close();
}

/// Small helpers for row conversion.
extension RowX on Map<String, Object?> {
  int intOf(String k) => (this[k] as num).toInt();
  int? intOrNull(String k) => (this[k] as num?)?.toInt();
  String str(String k) => this[k] as String;
  String? strOrNull(String k) => this[k] as String?;
  bool boolOf(String k) => intOf(k) == 1;
  DateTime dateOf(String k) => DateTime.fromMillisecondsSinceEpoch(intOf(k));
  DateTime? dateOrNull(String k) {
    final v = intOrNull(k);
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }
}

int boolToInt(bool v) => v ? 1 : 0;
int ms(DateTime d) => d.millisecondsSinceEpoch;
