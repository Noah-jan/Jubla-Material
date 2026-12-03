/// Zustand eines Materials.
enum ItemCondition {
  good('gut', 'Gut'),
  used('used', 'Gebrauchsspuren'),
  repair('repair', 'Reparatur nötig'),
  broken('broken', 'Defekt');

  const ItemCondition(this.key, this.label);

  final String key;
  final String label;

  bool get needsAttention => this == repair || this == broken;

  static ItemCondition fromKey(String? key) => ItemCondition.values
      .firstWhere((c) => c.key == key, orElse: () => ItemCondition.good);
}

/// Ein Material (Gegenstand oder Verbrauchsmaterial) im Lager.
class Item {
  Item({
    required this.id,
    required this.name,
    this.category = '',
    this.location = '',
    this.quantity = 1,
    this.unit = 'Stk.',
    this.minQuantity = 0,
    this.condition = ItemCondition.good,
    this.notes = '',
    this.photo,
    this.nfcUid,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  final String id;
  String name;
  String category;

  /// Lagerort, z.B. "Materialraum › Regal 3".
  String location;
  int quantity;
  String unit;

  /// Mindestbestand; 0 = kein Mindestbestand.
  int minQuantity;
  ItemCondition condition;
  String notes;

  /// Dateiname des Fotos im Foto-Ordner der App (nicht der volle Pfad,
  /// damit Backups zwischen Geräten funktionieren).
  String? photo;

  /// Hardware-Kennung (UID) des verknüpften NFC-Stickers als Hex-String.
  String? nfcUid;

  final DateTime createdAt;
  DateTime updatedAt;

  bool get isBelowMinimum => minQuantity > 0 && quantity < minQuantity;

  Item copy() => Item.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'location': location,
        'quantity': quantity,
        'unit': unit,
        'minQuantity': minQuantity,
        'condition': condition.key,
        'notes': notes,
        'photo': photo,
        'nfcUid': nfcUid,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory Item.fromJson(Map<String, dynamic> json) => Item(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        category: json['category'] as String? ?? '',
        location: json['location'] as String? ?? '',
        quantity: (json['quantity'] as num?)?.toInt() ?? 0,
        unit: json['unit'] as String? ?? 'Stk.',
        minQuantity: (json['minQuantity'] as num?)?.toInt() ?? 0,
        condition: ItemCondition.fromKey(json['condition'] as String?),
        notes: json['notes'] as String? ?? '',
        photo: json['photo'] as String?,
        nfcUid: json['nfcUid'] as String?,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      );
}
