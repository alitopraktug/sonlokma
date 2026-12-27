// Kurgusal işletmeler. Fiyatlar kuruş; Aralık 2026 İstanbul menü ve raf fiyatlarına göre seçildi.
// Sokak adları uydurmadır, gerçek bir işletmenin adresi kullanılmaz.
const kadikoy = { district: 'Kadıköy', city: 'İstanbul' };

export const businesses = [
  { key: 'bakery', name: 'Kardeşler Simit Fırını', category: 'BAKERY', owner: 'demo',
    neighborhood: { name: 'Caferağa', ...kadikoy, lat: 40.9857, lng: 29.0256 },
    address: 'Taş Tezgâh Sok. No: 14, Caferağa, Kadıköy', lat: 40.9869, lng: 29.0262, donated: 3,
    packages: [
      { key: 'simit', title: 'Akşam Simit Paketi', original: 21000, price: 7900, quantity: 8,
        hints: ['3 susamlı simit', '2 açma', '1 peynirli poğaça'], allergens: ['GLUTEN', 'SESAME', 'MILK', 'EGGS'] },
      { key: 'borek', title: 'Börek ve Poğaça Kutusu', original: 32000, price: 12900, quantity: 5,
        hints: ['2 dilim su böreği', '2 zeytinli poğaça'], allergens: ['GLUTEN', 'MILK', 'EGGS'] },
      { key: 'ekmek', title: 'Günün Ekmekleri', original: 16000, price: 5900, quantity: 6,
        hints: ['1 ekşi mayalı ekmek', '2 sandviç ekmeği'], allergens: ['GLUTEN'] }
    ] },
  { key: 'market', name: 'Bizim Sokak Manavı', category: 'MARKET', opens: 18, closes: 22,
    neighborhood: { name: 'Osmanağa', ...kadikoy, lat: 40.9915, lng: 29.0275 },
    address: 'Asma Dalı Sok. No: 7, Osmanağa, Kadıköy', lat: 40.9908, lng: 29.0281, donated: 1,
    packages: [
      { key: 'meyve', title: 'Karışık Meyve Paketi', original: 24000, price: 8900, quantity: 7,
        hints: ['1 kg elma', '1 kg mandalina', 'Yarım kg muz'], allergens: [] },
      { key: 'sebze', title: 'Çorbalık Sebze Paketi', original: 21000, price: 7500, quantity: 6,
        hints: ['Domates', 'Havuç', 'Patates', 'Maydanoz'], allergens: [] }
    ] },
  { key: 'cafe', name: 'Rıhtım Arası Kahve', category: 'CAFE', opens: 19, closes: 23,
    neighborhood: { name: 'Rasimpaşa', ...kadikoy, lat: 40.9962, lng: 29.0291 },
    address: 'İskele Feneri Sok. No: 22, Rasimpaşa, Kadıköy', lat: 40.9956, lng: 29.0284, donated: 2,
    packages: [
      { key: 'tatli', title: 'Günün Tatlıları', original: 48000, price: 18900, quantity: 4,
        hints: ['1 dilim cheesecake', '1 dilim havuçlu kek'], allergens: ['GLUTEN', 'MILK', 'EGGS', 'NUTS'] },
      { key: 'sandvic', title: 'Sandviç ve Kurabiye Paketi', original: 34000, price: 13900, quantity: 5,
        hints: ['1 beyaz peynirli sandviç', '2 kurabiye'], allergens: ['GLUTEN', 'MILK', 'EGGS'] }
    ] },
  { key: 'patisserie', name: 'Mercan Pastanesi 1987', category: 'BAKERY', opens: 18, closes: 22,
    neighborhood: { name: 'Kuzguncuk', district: 'Üsküdar', city: 'İstanbul', lat: 41.0363, lng: 29.0302 },
    address: 'Sardunya Bahçesi Sok. No: 3, Kuzguncuk, Üsküdar', lat: 41.0358, lng: 29.0308, donated: 1,
    packages: [
      { key: 'ekler', title: 'Pastane Sürpriz Kutusu', original: 42000, price: 16900, quantity: 5,
        hints: ['4 ekler', '1 dilim yaş pasta'], allergens: ['GLUTEN', 'MILK', 'EGGS'] },
      { key: 'kurabiye', title: 'Tatlı Tuzlu Kurabiye Kutusu', original: 26000, price: 9900, quantity: 6,
        hints: ['250 g tuzlu kurabiye', '250 g un kurabiyesi'],
        allergens: ['GLUTEN', 'MILK', 'EGGS', 'SESAME'] }
    ] },
  { key: 'restaurant', name: 'Hatice Abla Ev Yemekleri', category: 'RESTAURANT', opens: 19, closes: 22,
    neighborhood: { name: 'Acıbadem', ...kadikoy, lat: 41.0040, lng: 29.0440 },
    address: 'Defne Yaprağı Sok. No: 11, Acıbadem, Kadıköy', lat: 41.0034, lng: 29.0431, donated: 2,
    packages: [
      { key: 'evyemegi', title: 'Ev Yemeği Kutusu', original: 32000, price: 11990, quantity: 6,
        hints: ['Kuru fasulye', 'Pirinç pilavı', 'Mevsim salata'], allergens: ['MILK'] },
      { key: 'zeytinyagli', title: 'Zeytinyağlı Tabağı', original: 28000, price: 10900, quantity: 4,
        hints: ['Zeytinyağlı taze fasulye', 'Yaprak sarma', 'Ekmek'], allergens: ['GLUTEN'] }
    ] }
];

// Demo müşterinin geçmiş siparişleri: kaç gün önce, hangi paket.
export const pastOrders = [
  { business: 'bakery', package: 'simit', daysAgo: 2 },
  { business: 'restaurant', package: 'evyemegi', daysAgo: 5 },
  { business: 'cafe', package: 'tatli', daysAgo: 9 }
];

export const photoFile = (business, pack) => business.key + '-' + pack.key + '.jpg';

export function photoUrl(baseUrl, business, pack) {
  return baseUrl ? new globalThis.URL(photoFile(business, pack), baseUrl).href : null;
}
