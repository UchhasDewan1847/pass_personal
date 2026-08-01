import 'dart:convert';

/// Broad grouping for vault entries. `custom` covers anything else the user
/// wants to store — the field list is free-form regardless of category.
enum ItemCategory {
  login('Login'),
  bank('Bank Account'),
  card('Card'),
  idDocument('ID Document'),
  note('Secure Note'),
  custom('Other');

  const ItemCategory(this.label);
  final String label;

  static ItemCategory fromName(String name) => ItemCategory.values.firstWhere(
        (c) => c.name == name,
        orElse: () => ItemCategory.custom,
      );
}

/// One labeled value inside an item, e.g. ("Password", "hunter2", sensitive)
/// or ("Account no.", "0123456789", sensitive) or ("Branch", "Gulshan", not).
/// Sensitive fields are masked in the UI until a biometric/PIN re-check.
class ItemField {
  const ItemField({
    required this.label,
    required this.value,
    this.isSensitive = true,
  });

  final String label;
  final String value;
  final bool isSensitive;

  Map<String, dynamic> toJson() =>
      {'label': label, 'value': value, 'sensitive': isSensitive};

  factory ItemField.fromJson(Map<String, dynamic> json) => ItemField(
        label: json['label'] as String,
        value: json['value'] as String,
        isSensitive: json['sensitive'] as bool? ?? true,
      );

  ItemField copyWith({String? label, String? value, bool? isSensitive}) =>
      ItemField(
        label: label ?? this.label,
        value: value ?? this.value,
        isSensitive: isSensitive ?? this.isSensitive,
      );
}

/// A vault entry: a title, a category, and any number of labeled fields.
class VaultItem {
  const VaultItem({
    required this.id,
    required this.title,
    required this.category,
    required this.fields,
    this.notes = '',
    required this.createdAt,
    required this.updatedAt,
    this.isFavorite = false,
  });

  final String id;
  final String title;
  final ItemCategory category;
  final List<ItemField> fields;
  final String notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isFavorite;

  static String encodeFields(List<ItemField> fields) =>
      jsonEncode(fields.map((f) => f.toJson()).toList());

  static List<ItemField> decodeFields(String json) => (jsonDecode(json) as List)
      .map((e) => ItemField.fromJson(e as Map<String, dynamic>))
      .toList();

  VaultItem copyWith({
    String? title,
    ItemCategory? category,
    List<ItemField>? fields,
    String? notes,
    DateTime? updatedAt,
    bool? isFavorite,
  }) =>
      VaultItem(
        id: id,
        title: title ?? this.title,
        category: category ?? this.category,
        fields: fields ?? this.fields,
        notes: notes ?? this.notes,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        isFavorite: isFavorite ?? this.isFavorite,
      );
}
