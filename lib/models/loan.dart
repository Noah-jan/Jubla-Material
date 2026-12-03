/// Eine Ausleihe: Material, das z.B. fürs Sommerlager oder an eine Gruppe
/// herausgegeben wurde.
class Loan {
  Loan({
    required this.id,
    required this.itemId,
    required this.quantity,
    required this.borrower,
    DateTime? since,
    this.due,
    this.returnedAt,
    this.note = '',
  }) : since = since ?? DateTime.now();

  final String id;
  final String itemId;
  int quantity;

  /// An wen / wofür, z.B. "Sommerlager 2027" oder "Gruppe Wölfe".
  String borrower;
  DateTime since;
  DateTime? due;
  DateTime? returnedAt;
  String note;

  bool get isOpen => returnedAt == null;

  bool isOverdue([DateTime? now]) {
    if (!isOpen || due == null) return false;
    final today = _dateOnly(now ?? DateTime.now());
    return _dateOnly(due!).isBefore(today);
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  Map<String, dynamic> toJson() => {
        'id': id,
        'itemId': itemId,
        'quantity': quantity,
        'borrower': borrower,
        'since': since.toIso8601String(),
        'due': due?.toIso8601String(),
        'returnedAt': returnedAt?.toIso8601String(),
        'note': note,
      };

  factory Loan.fromJson(Map<String, dynamic> json) => Loan(
        id: json['id'] as String,
        itemId: json['itemId'] as String,
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        borrower: json['borrower'] as String? ?? '',
        since: DateTime.tryParse(json['since'] as String? ?? ''),
        due: DateTime.tryParse(json['due'] as String? ?? ''),
        returnedAt: DateTime.tryParse(json['returnedAt'] as String? ?? ''),
        note: json['note'] as String? ?? '',
      );
}
