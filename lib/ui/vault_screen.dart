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

enum _SortMode {
  name('Name (A-Z)'),
  recent('Recently updated');

  const _SortMode(this.label);
  final String label;
}

class VaultScreen extends ConsumerStatefulWidget {
  const VaultScreen({super.key});

  @override
  ConsumerState<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends ConsumerState<VaultScreen> {
  String _query = '';
  ItemCategory? _filter;
  _SortMode _sort = _SortMode.name;

  Future<void> _toggleFavorite(VaultItem item) async {
    final session = ref.read(sessionProvider);
    if (session is! SessionUnlocked) return;
    await session.db.setFavorite(item.id, !item.isFavorite);
  }

  Future<void> _delete(VaultItem item) async {
    final session = ref.read(sessionProvider);
    if (session is! SessionUnlocked) return;
    await session.db.deleteItem(item.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Deleted "${item.title}".'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => session.db.upsertItem(item),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(vaultItemsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset('assets/logo.png', height: 32),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text('PassPersonal', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<_SortMode>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (mode) => setState(() => _sort = mode),
            itemBuilder: (context) => [
              for (final mode in _SortMode.values)
                PopupMenuItem(value: mode, child: Text(mode.label)),
            ],
          ),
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
                }).toList()
                  ..sort((a, b) {
                    if (a.isFavorite != b.isFavorite) {
                      return a.isFavorite ? -1 : 1;
                    }
                    return switch (_sort) {
                      _SortMode.name => a.title
                          .toLowerCase()
                          .compareTo(b.title.toLowerCase()),
                      _SortMode.recent => b.updatedAt.compareTo(a.updatedAt),
                    };
                  });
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
                    return Dismissible(
                      key: ValueKey(item.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: Theme.of(context).colorScheme.errorContainer,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Icon(
                          Icons.delete_outline,
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                      ),
                      onDismissed: (_) => _delete(item),
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Icon(categoryIcon(item.category)),
                        ),
                        title: Text(item.title),
                        subtitle: Text(item.category.label),
                        trailing: IconButton(
                          tooltip: item.isFavorite
                              ? 'Remove from favorites'
                              : 'Add to favorites',
                          icon: Icon(
                            item.isFavorite ? Icons.star : Icons.star_border,
                            color: item.isFavorite ? Colors.amber : null,
                          ),
                          onPressed: () => _toggleFavorite(item),
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ItemDetailScreen(itemId: item.id),
                          ),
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
