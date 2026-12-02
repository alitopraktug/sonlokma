// The names on the wire come from the OpenAPI Category and Allergen enums.
enum PackageCategory {
  bakery('BAKERY', 'Fırın'),
  cafe('CAFE', 'Kafe'),
  restaurant('RESTAURANT', 'Restoran'),
  market('MARKET', 'Market');

  const PackageCategory(this.code, this.label);

  final String code;
  final String label;
}

enum PackageAllergen {
  gluten('GLUTEN', 'Gluten'),
  crustaceans('CRUSTACEANS', 'Kabuklular'),
  eggs('EGGS', 'Yumurta'),
  fish('FISH', 'Balık'),
  peanuts('PEANUTS', 'Yer fıstığı'),
  soy('SOY', 'Soya'),
  milk('MILK', 'Süt'),
  nuts('NUTS', 'Sert kabuklu yemişler'),
  celery('CELERY', 'Kereviz'),
  mustard('MUSTARD', 'Hardal'),
  sesame('SESAME', 'Susam'),
  sulphites('SULPHITES', 'Sülfitler'),
  lupin('LUPIN', 'Acı bakla'),
  molluscs('MOLLUSCS', 'Yumuşakçalar');

  const PackageAllergen(this.code, this.label);

  final String code;
  final String label;
}
