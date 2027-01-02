const style = `body{margin:0;background:#f6efe2;color:#2b2118;font:17px/1.5 system-ui,sans-serif}
main{max-width:26rem;margin:0 auto;padding:24px 20px}
.note{background:#fff;border:2px dashed #a8481f;border-radius:12px;padding:12px 16px}
.total{font-size:2rem;font-weight:600;margin:24px 0 4px}
button,a{display:block;box-sizing:border-box;width:100%;min-height:48px;margin-top:12px;padding:12px;border-radius:12px;
border:1px solid #2b2118;background:#2b2118;color:#fff;font:inherit;text-align:center;text-decoration:none}
button.plain{background:transparent;color:#2b2118}`;

const lira = kurus => new Intl.NumberFormat('tr-TR', { style: 'currency', currency: 'TRY' }).format(kurus / 100);

// The app closes its web view on this path. The server route itself is the provider callback.
const back = '../callback';

const views = {
  WAITING: payment => `<p class="total">${lira(payment.amountKurus)}</p><p>Sipariş tutarı</p>
<form method="post"><button name="sonuc" value="onay">Ödenmiş say</button>
<button class="plain" name="sonuc" value="ret">Ödeme başarısız olsun</button></form>`,
  PAID: () => `<h2>Deneme ödemesi tamam</h2><p>Siparişin ödenmiş sayıldı. Uygulamaya dönüyorsun.</p>
<a href="${back}">Uygulamaya dön</a>`,
  DECLINED: () => `<h2>Ödeme başarısız oldu</h2>
<p>Bu sayfayı kapat. Rezervasyon süren dolmadıysa uygulamadan yeniden deneyebilirsin.</p>`,
  EXPIRED: () => `<h2>Rezervasyon süresi doldu</h2><p>Bu sayfayı kapatıp paketi yeniden ayırabilirsin.</p>`,
  MISSING: () => `<h2>Sayfa bulunamadı</h2><p>Bu sayfayı kapatıp ödemeyi uygulamadan yeniden aç.</p>`
};

export function demoPaymentPage(payment) {
  const status = payment?.status ?? 'MISSING';
  return `<!doctype html>
<html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex">${status === 'PAID' ? `<meta http-equiv="refresh" content="2;url=${back}">` : ''}
<title>Deneme ödemesi</title><style>${style}</style></head>
<body><main><h1>Deneme ödemesi</h1>
<p class="note"><strong>Para çekilmez.</strong> Bu sayfa yalnız demo içindir. Kart bilgisi istenmez.</p>
${views[status](payment)}</main></body></html>`;
}
