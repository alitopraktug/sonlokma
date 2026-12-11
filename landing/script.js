// SonLokma landing: iki küçük etkileşim, kütüphane yok.

// 1) Ziyaretçinin saatine göre giriş cümlesi. Uydurma veri yok; sadece saat.
(function clock() {
  const el = document.querySelector('[data-clock]');
  if (!el) return;
  const now = new Date();
  const h = now.getHours();
  const hhmm = now.toLocaleTimeString('tr-TR', { hour: '2-digit', minute: '2-digit' });
  let msg;
  if (h < 11) msg = 'akşam paketleri birkaç saat sonra açılır.';
  else if (h < 16) msg = 'akşam paketleri birazdan vitrine çıkar.';
  else if (h < 22) msg = 'mahallendeki vitrinler kapanmak üzere.';
  else msg = 'bugünün paketleri bitti, yarın akşam yine buradayız.';
  el.textContent = `Saat ${hhmm} · ${msg}`;
})();

// 2) Askılık: 1–10 arası seçilen kadar kraft etiket asılır.
(function rail() {
  const pegs = document.querySelector('[data-pegs]');
  const out = document.querySelector('[data-count]');
  const note = document.querySelector('[data-note]');
  if (!pegs || !out) return;
  const MIN = 1, MAX = 10;
  let n = 3;

  for (let i = 0; i < MAX; i++) {
    const peg = document.createElement('span');
    peg.className = 'peg';
    peg.style.setProperty('--i', i);
    peg.innerHTML = '<i class="hook-wire"></i><b class="ktag">askıda</b>';
    pegs.appendChild(peg);
  }

  function render() {
    out.textContent = n;
    pegs.querySelectorAll('.peg').forEach((p, i) => p.classList.toggle('on', i < n));
    if (note) {
      note.textContent = n === 1
        ? '1 paket bırakırsan, akşam 1 kişi sofraya oturur.'
        : `${n} paket bırakırsan, akşam ${n} kişi sofraya oturur.`;
    }
    document.querySelector('[data-step="-1"]').disabled = n <= MIN;
    document.querySelector('[data-step="1"]').disabled = n >= MAX;
  }

  document.querySelectorAll('[data-step]').forEach((b) =>
    b.addEventListener('click', () => {
      n = Math.min(MAX, Math.max(MIN, n + Number(b.dataset.step)));
      render();
    }),
  );
  render();
})();
