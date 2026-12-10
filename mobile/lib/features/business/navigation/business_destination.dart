/// İşletme alt menüsünün tek rota ve etiket kaynağı.
enum BusinessDestination {
  packages('/business', 'Paketler'),
  orders('/business/orders', 'Siparişler'),
  qr('/business/qr', 'QR okut'),
  summary('/business/summary', 'Özet');

  const BusinessDestination(this.path, this.label);

  final String path;
  final String label;
}

const businessSuspendedPath = '/business/suspended';

const businessPackageCreateSegment = 'packages/new';
const businessPackageCreatePath = '/business/$businessPackageCreateSegment';
