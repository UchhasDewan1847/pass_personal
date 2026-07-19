import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../app/session.dart';
import '../core/model/vault_item.dart';
import 'item_edit_screen.dart';
import 'reauth.dart';
import 'vault_screen.dart';

class ItemDetailScreen extends ConsumerStatefulWidget {
  const ItemDetailScreen({super.key, required this.itemId});

  final String itemId;

  @override
  ConsumerState<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends ConsumerState<ItemDetailScreen> {
  /// Indices of sensitive fields the user has revealed this visit.
  final Set<int> _revealed = {};

  Future<void> _copy(ItemField field) async {
    final settings = await ref.read(settingsProvider.future);
    await ref.read(secureClipboardProvider).copy(
          field.value,
          clearAfter: Duration(seconds: settings.clipboardClearSeconds),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${field.label} copied — clears in '
          '${settings.clipboardClearSeconds}s.',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _reveal(int index, ItemField field) async {
    final ok = await reauthenticate(
      context,
      ref,
      reason: 'Reveal "${field.label}"',
    );
    if (ok && mounted) setState(() => _revealed.add(index));
  }

  Future<void> _delete(VaultItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${item.title}"?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final session = ref.read(sessionProvider);
    if (session is! SessionUnlocked) return;
    await session.db.deleteItem(item.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(vaultItemsProvider);
    final item = itemsAsync.value
        ?.where((i) => i.id == widget.itemId)
        .firstOrNull;
    if (item == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(item.title),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ItemEditScreen(existing: item),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(item),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(child: Icon(categoryIcon(item.category))),
            title: Text(item.category.label),
            subtitle: Text(
              'Updated ${item.updatedAt.toLocal().toString().split('.').first}',
            ),
          ),
          const Divider(),
          for (var i = 0; i < item.fields.length; i++)
            _buildField(i, item.fields[i]),
          if (item.notes.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Notes', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(item.notes),
          ],
        ],
      ),
    );
  }

  Widget _buildField(int index, ItemField field) {
    final hidden = field.isSensitive && !_revealed.contains(index);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(
          field.label,
          style: Theme.of(context).textTheme.labelMedium,
        ),
        subtitle: Text(
          hidden ? '••••••••' : field.value,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                fontFamily: 'monospace',
              ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (field.isSensitive)
              IconButton(
                tooltip: hidden ? 'Reveal (fingerprint)' : 'Hide',
                icon: Icon(
                  hidden ? Icons.visibility_outlined : Icons.visibility_off,
                ),
                onPressed: () => hidden
                    ? _reveal(index, field)
                    : setState(() => _revealed.remove(index)),
              ),
            IconButton(
              tooltip: 'Copy',
              icon: const Icon(Icons.copy_outlined),
              onPressed: () => _copy(field),
            ),
          ],
        ),
      ),
    );
  }
}
