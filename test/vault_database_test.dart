import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pass_personal/core/model/vault_item.dart';
import 'package:pass_personal/core/storage/vault_database.dart';

void main() {
  late VaultDatabase db;

  setUp(() => db = VaultDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  VaultItem item(String id, String title,
          {ItemCategory category = ItemCategory.login}) =>
      VaultItem(
        id: id,
        title: title,
        category: category,
        fields: const [
          ItemField(label: 'Username', value: 'alice', isSensitive: false),
          ItemField(label: 'Password', value: 's3cret'),
        ],
        notes: 'note',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 2),
      );

  test('upsert + watch round-trips items with fields intact', () async {
    await db.upsertItem(item('a', 'Facebook'));
    await db.upsertItem(item('b', 'Bank', category: ItemCategory.bank));

    final items = await db.watchAll().first;
    expect(items.length, 2);
    final bank = items.singleWhere((i) => i.id == 'b');
    expect(bank.category, ItemCategory.bank);
    expect(bank.fields[1].label, 'Password');
    expect(bank.fields[1].value, 's3cret');
    expect(bank.fields[1].isSensitive, isTrue);
    expect(bank.fields[0].isSensitive, isFalse);
  });

  test('upsert with existing id updates instead of duplicating', () async {
    await db.upsertItem(item('a', 'Facebook'));
    await db.upsertItem(item('a', 'Facebook (personal)'));
    final items = await db.watchAll().first;
    expect(items.length, 1);
    expect(items.single.title, 'Facebook (personal)');
  });

  test('deleteItem removes only that item', () async {
    await db.upsertItem(item('a', 'One'));
    await db.upsertItem(item('b', 'Two'));
    await db.deleteItem('a');
    final items = await db.watchAll().first;
    expect(items.single.id, 'b');
  });

  test('deleteAllItems empties the vault', () async {
    await db.upsertItem(item('a', 'One'));
    await db.upsertItem(item('b', 'Two'));
    await db.deleteAllItems();
    expect(await db.watchAll().first, isEmpty);
  });

  test('unknown category name degrades to custom, not crash', () {
    expect(ItemCategory.fromName('nonsense'), ItemCategory.custom);
  });
}
