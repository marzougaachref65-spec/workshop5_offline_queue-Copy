import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/client.dart';

abstract class LocalQueueDataSource {
  Future<void> insertClientLocally(Client client);

  Future<List<Client>> getClients();

  Future<List<Client>> getUnsyncedClients();

  Future<void> markClientAsSynced(String id);

  Future<void> deleteClient(String id);

  Future<void> close();
}

class LocalQueueService implements LocalQueueDataSource {
  LocalQueueService._(this._database);

  static const String databaseName = 'waiting_room.db';
  static const String table = 'local_clients';

  final Database _database;

  /// Opens the persistent waiting room database.
  ///
  /// Pass [inMemory] to open an isolated in-memory database (used by tests) and
  /// [databaseFactory] to provide a platform-specific factory such as
  /// `databaseFactoryFfi`.
  static Future<LocalQueueService> open({
    DatabaseFactory? databaseFactory,
    String? path,
    bool inMemory = false,
  }) async {
    final factory = databaseFactory ?? databaseFactoryOrNull;
    if (factory == null) {
      throw StateError(
        'No database factory available. Initialize sqflite or pass a '
        'databaseFactory such as databaseFactoryFfi in tests.',
      );
    }

    final databasePath = inMemory
        ? inMemoryDatabasePath
        : (path ?? await _defaultPath());

    final database = await factory.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(version: 1, onCreate: _onCreate),
    );

    return LocalQueueService._(database);
  }

  static Future<String> _defaultPath() async {
    final directory = await getApplicationSupportDirectory();
    return p.join(directory.path, databaseName);
  }

  static Future<void> _onCreate(Database database, int version) async {
    await database.execute('''
      CREATE TABLE $table (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        lat REAL,
        lng REAL,
        created_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  @override
  Future<void> insertClientLocally(Client client) async {
    await _database.insert(
      table,
      client.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<Client>> getClients() async {
    final rows = await _database.query(
      table,
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(Client.fromMap).toList(growable: false);
  }

  @override
  Future<List<Client>> getUnsyncedClients() async {
    final rows = await _database.query(
      table,
      where: 'is_synced = ?',
      whereArgs: [0],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(Client.fromMap).toList(growable: false);
  }

  @override
  Future<void> markClientAsSynced(String id) async {
    await _database.update(
      table,
      {'is_synced': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> deleteClient(String id) async {
    await _database.delete(table, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> close() => _database.close();
}
