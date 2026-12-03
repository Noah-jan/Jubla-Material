/// Status einer Reservation.
enum ReservationStatus {
  /// Reserviert, Material ist für den Zeitraum blockiert.
  active('active'),

  /// Material wurde abgeholt; daraus wurde eine Ausleihe.
  pickedUp('pickedUp'),

  /// Storniert.
  cancelled('cancelled');

  const ReservationStatus(this.key);
  final String key;

  static ReservationStatus fromKey(String? key) => ReservationStatus.values
      .firstWhere((s) => s.key == key, orElse: () => ReservationStatus.active);
}

/// Eine Reservation: Material ist für einen Zeitraum (ganze Tage, von–bis
/// inklusive) für jemanden vorgemerkt, z.B. «Sommerlager 2027».
class Reservation {
  Reservation({
    required this.id,
    required this.itemId,
    required this.quantity,
    required this.borrower,
    required DateTime from,
    required DateTime to,
    this.note = '',
    this.status = ReservationStatus.active,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : from = dateOnly(from),
       to = dateOnly(to),
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  final String id;
  final String itemId;
  int quantity;
  String borrower;
  DateTime from;
  DateTime to;
  String note;
  ReservationStatus status;
  final DateTime createdAt;
  DateTime updatedAt;

  bool get isActive => status == ReservationStatus.active;

  /// Reservation liegt komplett in der Vergangenheit.
  bool isPast([DateTime? now]) => to.isBefore(dateOnly(now ?? DateTime.now()));

  /// Zeitraum hat begonnen (Abholung fällig).
  bool hasStarted([DateTime? now]) =>
      !from.isAfter(dateOnly(now ?? DateTime.now()));

  Map<String, dynamic> toJson() => {
    'id': id,
    'itemId': itemId,
    'quantity': quantity,
    'borrower': borrower,
    'from': _ymd(from),
    'to': _ymd(to),
    'note': note,
    'status': status.key,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory Reservation.fromJson(Map<String, dynamic> json) => Reservation(
    id: json['id'] as String,
    itemId: json['itemId'] as String,
    quantity: (json['quantity'] as num?)?.toInt() ?? 1,
    borrower: json['borrower'] as String? ?? '',
    from: DateTime.tryParse(json['from'] as String? ?? '') ?? DateTime.now(),
    to: DateTime.tryParse(json['to'] as String? ?? '') ?? DateTime.now(),
    note: json['note'] as String? ?? '',
    status: ReservationStatus.fromKey(json['status'] as String?),
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
  );
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
