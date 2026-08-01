import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../model/vault_item.dart';

part 'vault_database.g.dart';

@DataClassName('VaultItemRow')
class VaultItems extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get category => text()();
  TextColumn get fieldsJson => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [VaultItems])
class VaultDatabase extends _$VaultDatabase {
  VaultDatabase(super.executor);

  /// Opens the on-device vault, encrypted with SQLCipher keyed by the DEK.
  /// The database file is unreadable without the key and lives in the
  /// app-private sandbox, so it is destroyed on uninstall.
  factory VaultDatabase.encrypted(Uint8List dek) =>
      VaultDatabase(_openEncrypted(dek));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(vaultItems, vaultItems.isFavorite);
          }
        },
      );

  Stream<List<VaultItem>> watchAll() => (select(vaultItems)
        ..orderBy([(t) => OrderingTerm.asc(t.title)]))
      .watch()
      .map((rows) => rows.map(_toModel).toList());

  Future<void> upsertItem(VaultItem item) =>
      into(vaultItems).insertOnConflictUpdate(_toRow(item));

  Future<void> setFavorite(String id, bool isFavorite) =>
      (update(vaultItems)..where((t) => t.id.equals(id)))
          .write(VaultItemsCompanion(isFavorite: Value(isFavorite)));

  Future<void> deleteItem(String id) =>
      (delete(vaultItems)..where((t) => t.id.equals(id))).go();

  /// Panic wipe: drops every row. Called by the opt-in
  /// wipe-after-N-failed-attempts policy and by explicit "destroy vault".
  Future<void> deleteAllItems() => delete(vaultItems).go();

  static VaultItem _toModel(VaultItemRow row) => VaultItem(
        id: row.id,
        title: row.title,
        category: ItemCategory.fromName(row.category),
        fields: VaultItem.decodeFields(row.fieldsJson),
        notes: row.notes,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
        isFavorite: row.isFavorite,
      );

  static VaultItemRow _toRow(VaultItem item) => VaultItemRow(
        id: item.id,
        title: item.title,
        category: item.category.name,
        fieldsJson: VaultItem.encodeFields(item.fields),
        notes: item.notes,
        createdAt: item.createdAt,
        updatedAt: item.updatedAt,
        isFavorite: item.isFavorite,
      );
}

LazyDatabase _openEncrypted(Uint8List dek) {
  final hexKey =
      dek.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return LazyDatabase(() async {
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, 'vault.db'));
    return NativeDatabase(
      file,
      setup: (db) {
        // Keys the database; must be the first statement executed.
        db.execute("PRAGMA key = \"x'$hexKey'\";");
        // Fail loudly if we ever link plain sqlite3 instead of SQLCipher —
        // that would silently store the vault unencrypted.
        final cipherVersion =
            db.select('PRAGMA cipher_version;');
        if (cipherVersion.isEmpty) {
          throw StateError(
            'SQLCipher not available: refusing to open vault unencrypted.',
          );
        }
        db.execute('PRAGMA cipher_memory_security = ON;');
      },
    );
  });
}
