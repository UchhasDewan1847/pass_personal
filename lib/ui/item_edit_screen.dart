import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../app/session.dart';
import '../core/model/vault_item.dart';
import '../core/password_generator.dart';

bool _looksLikePassword(String label) {
  final l = label.toLowerCase();
  return l.contains('password') || l.contains('passphrase');
}

/// Sensible starting fields per category; the user can add/remove freely.
List<ItemField> defaultFieldsFor(ItemCategory category) => switch (category) {
      ItemCategory.login => const [
          ItemField(label: 'Username / email', value: '', isSensitive: false),
          ItemField(label: 'Password', value: ''),
        ],
      ItemCategory.bank => const [
          ItemField(label: 'Account number', value: ''),
          ItemField(label: 'Branch', value: '', isSensitive: false),
        ],
      ItemCategory.card => const [
          ItemField(label: 'Card number', value: ''),
          ItemField(label: 'Expiry', value: '', isSensitive: false),
          ItemField(label: 'CVV', value: ''),
          ItemField(label: 'PIN', value: ''),
        ],
      ItemCategory.idDocument => const [
          ItemField(label: 'Document number', value: ''),
        ],
      ItemCategory.note || ItemCategory.custom => const [
          ItemField(label: 'Value', value: ''),
        ],
    };

class ItemEditScreen extends ConsumerStatefulWidget {
  const ItemEditScreen({super.key, this.existing});

  /// Null when creating a new entry.
  final VaultItem? existing;

  @override
  ConsumerState<ItemEditScreen> createState() => _ItemEditScreenState();
}

class _FieldControllers {
  _FieldControllers(ItemField field)
      : label = TextEditingController(text: field.label),
        value = TextEditingController(text: field.value),
        isSensitive = field.isSensitive;

  final TextEditingController label;
  final TextEditingController value;
  bool isSensitive;
  /// Editing-time-only peek at a sensitive value; does not change
  /// [isSensitive], which is what actually gets persisted.
  bool revealed = false;

  ItemField toField() => ItemField(
        label: label.text.trim(),
        value: value.text,
        isSensitive: isSensitive,
      );

  void dispose() {
    label.dispose();
    value.dispose();
  }
}

class _ItemEditScreenState extends ConsumerState<ItemEditScreen> {
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late ItemCategory _category;
  late List<_FieldControllers> _fields;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _title = TextEditingController(text: existing?.title ?? '');
    _notes = TextEditingController(text: existing?.notes ?? '');
    _category = existing?.category ?? ItemCategory.login;
    _fields = (existing?.fields ?? defaultFieldsFor(_category))
        .map(_FieldControllers.new)
        .toList();
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  void _changeCategory(ItemCategory? category) {
    if (category == null || category == _category) return;
    setState(() {
      _category = category;
      // Only swap in template fields if the user hasn't typed anything yet.
      final untouched = _fields.every((f) => f.value.text.isEmpty);
      if (widget.existing == null && untouched) {
        for (final f in _fields) {
          f.dispose();
        }
        _fields =
            defaultFieldsFor(category).map(_FieldControllers.new).toList();
      }
    });
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Give this entry a title.')),
      );
      return;
    }
    final session = ref.read(sessionProvider);
    if (session is! SessionUnlocked) return;
    setState(() => _busy = true);

    final now = DateTime.now();
    final fields = _fields
        .map((f) => f.toField())
        .where((f) => f.label.isNotEmpty || f.value.isNotEmpty)
        .toList();
    final item = VaultItem(
      id: widget.existing?.id ?? const Uuid().v4(),
      title: title,
      category: _category,
      fields: fields,
      notes: _notes.text,
      createdAt: widget.existing?.createdAt ?? now,
      updatedAt: now,
    );
    await session.db.upsertItem(item);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New entry' : 'Edit entry'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _save,
            child: const Text('Save'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Title (e.g. Facebook, DBBL, Passport)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<ItemCategory>(
            initialValue: _category,
            decoration: const InputDecoration(
              labelText: 'Category',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final c in ItemCategory.values)
                DropdownMenuItem(value: c, child: Text(c.label)),
            ],
            onChanged: _changeCategory,
          ),
          const SizedBox(height: 20),
          Text('Fields', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Mark a field sensitive to keep it masked until you confirm '
            'with fingerprint or PIN.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _fields.length; i++) _buildFieldEditor(i),
          OutlinedButton.icon(
            onPressed: () => setState(
              () => _fields.add(
                _FieldControllers(const ItemField(label: '', value: '')),
              ),
            ),
            icon: const Icon(Icons.add),
            label: const Text('Add field'),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _notes,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Notes',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildFieldEditor(int index) {
    final field = _fields[index];
    final isPassword = _looksLikePassword(field.label.text);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            TextField(
              controller: field.label,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Label',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: field.value,
              obscureText: field.isSensitive && !field.revealed,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Value',
                isDense: true,
                border: const OutlineInputBorder(),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isPassword)
                      IconButton(
                        tooltip: 'Generate a strong password',
                        icon: const Icon(Icons.autorenew),
                        onPressed: () => setState(() {
                          field.value.text = generatePassword();
                          field.revealed = true;
                        }),
                      ),
                    if (field.isSensitive)
                      IconButton(
                        tooltip: field.revealed
                            ? 'Hide while editing'
                            : 'Show while editing',
                        icon: Icon(
                          field.revealed
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () => setState(
                          () => field.revealed = !field.revealed,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (isPassword && field.value.text.isNotEmpty) ...[
              const SizedBox(height: 8),
              _PasswordStrengthMeter(password: field.value.text),
            ],
            Row(
              children: [
                Expanded(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Sensitive'),
                    value: field.isSensitive,
                    onChanged: (v) => setState(() => field.isSensitive = v),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove field',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() {
                    _fields.removeAt(index).dispose();
                  }),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordStrengthMeter extends StatelessWidget {
  const _PasswordStrengthMeter({required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final strength = estimatePasswordStrength(password);
    final color = switch (strength) {
      PasswordStrength.empty => Colors.grey,
      PasswordStrength.weak => Colors.red,
      PasswordStrength.fair => Colors.orange,
      PasswordStrength.good => Colors.lightGreen,
      PasswordStrength.strong => Colors.green,
    };
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: strength.score,
              minHeight: 6,
              backgroundColor: color.withValues(alpha: 0.2),
              color: color,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(strength.label, style: TextStyle(color: color, fontSize: 12)),
      ],
    );
  }
}
