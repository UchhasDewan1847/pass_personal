import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../app/session.dart';
import '../core/model/vault_item.dart';
import 'export_flow.dart';
import 'item_detail_screen.dart';
import 'item_edit_screen.dart';
import 'settings_screen.dart';

IconData categoryIcon(ItemCategory category) => switch (category) {
      ItemCategory.login => Icons.alternate_email,
      ItemCategory.bank => Icons.account_balance,
      ItemCategory.card => Icons.credit_card,
      ItemCategory.idDocument => Icons.badge,
      ItemCategory.note => Icons.sticky_note_2_outlined,
      ItemCategory.custom => Icons.folder_outlined,
    };

class VaultScreen extends ConsumerStatefulWidget {
  const VaultScreen({super.key});

  @override
  ConsumerState<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends ConsumerState<VaultScreen> {
  String _query = '';
  ItemCategory? _filter;

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(vaultItemsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('PassPersonal'),
        actions: [
          IconButton(
            tooltip: 'Export to PDF',
            icon: const Icon(Icons.ios_share),
            onPressed: () => runExportFlow(context, ref),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Lock vault',
            icon: const Icon(Icons.lock_outline),
            onPressed: () => ref.read(sessionProvider.notifier).lock(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ItemEditScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final category in ItemCategory.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(
                      label: Text(category.label),
                      selected: _filter == category,
                      onSelected: (selected) => setState(
                        () => _filter = selected ? category : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: itemsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Failed to load vault: $e')),
              data: (items) {
                final visible = items.where((item) {
                  if (_filter != null && item.category != _filter) return false;
                  if (_query.isEmpty) return true;
                  return item.title
                      .toLowerCase()
                      .contains(_query.toLowerCase());
                }).toList();
                if (visible.isEmpty) {
                  return Center(
                    child: Text(
                      items.isEmpty
                          ? 'Nothing here yet.\nAdd your first entry.'
                          : 'No matches.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final item = visible[index];
                    return ListTile(
                      leading: CircleAvatar(
                        child: Icon(categoryIcon(item.category)),
                      ),
                      title: Text(item.title),
                      subtitle: Text(item.category.label),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ItemDetailScreen(itemId: item.id),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
