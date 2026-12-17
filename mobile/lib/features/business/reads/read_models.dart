typedef BusinessJson = Map<String, dynamic>;

int _count(BusinessJson row, String key) {
  final n = row[key];
  if (n is! int || n < 0) throw FormatException(key);
  return n;
}

class PickupOrder {
  PickupOrder.fromJson(BusinessJson row)
    : id = row['id'] as String,
      packageId = row['packageId'] as String,
      quantity = _count(row, 'quantity'),
      pickupEnd = DateTime.parse(row['pickupEnd'] as String),
      claimed = switch (row['type']) {
        'CLAIM' => true,
        'PURCHASE' => false,
        _ => throw const FormatException('type'),
      },
      delivered = switch (row['status']) {
        'PICKED_UP' => true,
        'PAID' => false,
        _ => throw const FormatException('status'),
      } {
    if (quantity == 0 || id.isEmpty || packageId.isEmpty || !pickupEnd.isUtc) {
      throw const FormatException('order');
    }
  }
  final String id;
  final String packageId;
  final int quantity;
  final DateTime pickupEnd;
  final bool claimed;
  final bool delivered;
}

typedef PickupPage = ({List<PickupOrder> items, String? next});

class PoolSnapshot {
  PoolSnapshot.fromJson(BusinessJson row)
    : total = _count(row, 'total'),
      available = _count(row, 'available'),
      claimed = _count(row, 'claimed') {
    if (total != available + claimed) throw const FormatException('total');
  }
  final int total;
  final int available;
  final int claimed;
}

class DaySnapshot {
  DaySnapshot.fromJson(BusinessJson row)
    : date = row['date'] as String,
      sold = _count(row, 'sold'),
      delivered = _count(row, 'delivered'),
      claimed = _count(row, 'claimed'),
      carriedForward = _count(row, 'carriedForward');

  final String date;
  final int sold;
  final int delivered;
  final int claimed;
  final int carriedForward;
  bool get empty => sold + delivered + claimed + carriedForward == 0;
}

// Türkiye uses UTC+03 year-round for all SonLokma operating dates.
DateTime lastClosedDay(DateTime now) {
  final tr = now.toUtc().add(const Duration(hours: 3));
  return DateTime.utc(tr.year, tr.month, tr.day - 1);
}

String calendarKey(DateTime day) => DateTime.utc(
  day.year,
  day.month,
  day.day,
).toIso8601String().split('T').first;
