import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../app/providers.dart';
import '../core/export/pdf_exporter.dart';
import 'reauth.dart';

/// Full export flow: fresh identity check -> format choice (password-protected
/// by default, plain only past an explicit warning) -> PDF -> system share
/// sheet (save to Files, send, print — user's choice).
Future<void> runExportFlow(BuildContext context, WidgetRef ref) async {
  final authorized = await reauthenticate(
    context,
    ref,
    reason: 'Export the entire vault',
  );
  if (!authorized || !context.mounted) return;

  final choice = await showDialog<_ExportChoice>(
    context: context,
    builder: (_) => const _ExportDialog(),
  );
  if (choice == null || !context.mounted) return;

  final items = await ref.read(vaultItemsProvider.future);
  if (items.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vault is empty — nothing to export.')),
      );
    }
    return;
  }

  final bytes = await PdfExporter().export(items, password: choice.password);
  final stamp = DateTime.now()
      .toIso8601String()
      .split('.')
      .first
      .replaceAll(':', '-');
  await SharePlus.instance.share(ShareParams(
    files: [
      XFile.fromData(
        bytes,
        mimeType: 'application/pdf',
        name: 'passpersonal-export-$stamp.pdf',
      ),
    ],
    fileNameOverrides: ['passpersonal-export-$stamp.pdf'],
    subject: 'PassPersonal export',
  ));
}

class _ExportChoice {
  const _ExportChoice(this.password);

  /// Null means plain (unprotected) PDF.
  final String? password;
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog();

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  bool _protected = true;
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    if (_protected) {
      if (_password.text.length < 6) {
        setState(() => _error = 'Use at least 6 characters.');
        return;
      }
      if (_password.text != _confirm.text) {
        setState(() => _error = 'Passwords do not match.');
        return;
      }
      Navigator.of(context).pop(_ExportChoice(_password.text));
    } else {
      Navigator.of(context).pop(const _ExportChoice(null));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Export vault to PDF'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RadioGroup<bool>(
              groupValue: _protected,
              onChanged: (v) => setState(() => _protected = v ?? true),
              child: const Column(
                children: [
                  RadioListTile<bool>(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Password-protected (recommended)'),
                    subtitle: Text('AES-256; opens in any PDF reader.'),
                    value: true,
                  ),
                  RadioListTile<bool>(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Plain PDF'),
                    value: false,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (_protected) ...[
              TextField(
                controller: _password,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'PDF password',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _confirm,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'Repeat password',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ] else
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Warning: a plain PDF exposes ALL your secrets to anyone '
                    'who gets the file. Any app with access to it can read '
                    'everything.',
                    style:
                        TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(_protected ? 'Export' : 'Export unprotected'),
        ),
      ],
    );
  }
}
