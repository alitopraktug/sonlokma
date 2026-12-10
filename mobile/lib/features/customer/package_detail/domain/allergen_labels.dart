/// Kontrattaki 14 alerjen kodunun Türkçe adları (AB 1169/2011 listesi).
const allergenLabels = {
  'GLUTEN': 'Gluten',
  'CRUSTACEANS': 'Kabuklular',
  'EGGS': 'Yumurta',
  'FISH': 'Balık',
  'PEANUTS': 'Yer fıstığı',
  'SOY': 'Soya',
  'MILK': 'Süt',
  'NUTS': 'Sert kabuklu yemişler',
  'CELERY': 'Kereviz',
  'MUSTARD': 'Hardal',
  'SESAME': 'Susam',
  'SULPHITES': 'Sülfitler',
  'LUPIN': 'Acı bakla',
  'MOLLUSCS': 'Yumuşakçalar',
};

/// Bilinmeyen kod gelirse (kontrat genişlerse) ham kodu göster, gizleme: alerjen bilgisi kaybolmamalı.
String allergenLabel(String code) => allergenLabels[code] ?? code;
