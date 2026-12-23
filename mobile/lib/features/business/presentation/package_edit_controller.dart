import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../package_form/domain/package_options.dart';
import 'managed_package.dart';

class PackageEditController {
  PackageEditController(this.item);
  final ManagedPackage item;
  late String title = item.title;
  late String normal = ManagedPackage.lira(item.original);
  late String sale = ManagedPackage.lira(item.price);
  late String units = item.quantity.toString();
  late String content = item.hints.join('\n');
  late String image = item.photo ?? '';
  late bool accepts = item.suspendable;
  late PackageCategory kind = item.category;
  late final selected = {...item.allergens};
  late DateTime from = item.start;
  late DateTime until = item.end;

  static bool needsRefresh(Object error) =>
      error is ApiError && (error.statusCode == 404 || error.statusCode == 409);

  Future<void> save(ApiClient api) async {
    await item.update(
      api,
      name: title,
      normal: normal,
      sale: sale,
      units: units,
      acceptsDonations: accepts,
      kind: kind,
      selected: selected,
      content: content
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList(),
      image: image,
      from: from,
      until: until,
    );
  }
}
