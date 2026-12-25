// Uygulama turu: sayfa kaydıkça telefondaki ekranlar uygulamadaki sırayla ilerler.
// GSAP yüklenmezse ya da hareket azaltma açıksa adımlar düz liste olarak kalır.
(() => {
  if (!window.gsap || !window.ScrollTrigger || matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  const { gsap, ScrollTrigger } = window;
  gsap.registerPlugin(ScrollTrigger);

  const tour = document.querySelector('.tour');
  const steps = [...tour.querySelectorAll('.tour-steps li')];
  const img = (name) => `<img src="img/tur-${name}.webp" alt="" width="780" height="1688" fetchpriority="low" data-screen="${name}">`;
  const phone = document.createElement('div');
  phone.className = 'phone';
  phone.setAttribute('aria-hidden', 'true');
  phone.innerHTML = `<div class="screen">${img('kesfet')}<div class="list">${img('kesfet')}${img('kesfet2')}</div>
    ${['paket', 'odeme', 'fis', 'aski', 'isletme'].map(img).join('')}<span class="tap"></span></div>`;
  tour.querySelector('.tour-grid').append(phone);
  tour.classList.add('live');

  const at = (name) => phone.querySelector(`.screen > [data-screen="${name}"]`);
  const [first, second] = phone.querySelectorAll('.list img');
  const tap = phone.querySelector('.tap');
  // Listenin görünen kısmı görselin yüzde 80,1'i; iki parça uç uca kayar.
  const page = 80.1;
  gsap.set(second, { yPercent: page });
  gsap.set(['paket', 'odeme', 'fis', 'isletme'].map(at), { xPercent: 100 });
  gsap.set(at('aski'), { yPercent: 100 });

  // Her adım 1 birim sürer: önce dokunma, sonra ekran geçişi, sonra okuma payı.
  const tl = gsap.timeline({ defaults: { ease: 'power2.inOut' } });
  const press = (x, y, time) => tl
    .set(tap, { left: `${x}%`, top: `${y}%`, scale: 1.5 }, time)
    .to(tap, { opacity: 1, scale: 1, duration: 0.1 }, time)
    .to(tap, { opacity: 0, scale: 1.3, duration: 0.1 }, time + 0.14);
  const open = (name, time, axis = 'xPercent') => tl.to(at(name), { [axis]: 0, duration: 0.3 }, time);

  tl.to(first, { yPercent: -page, duration: 0.45 }, 0.25).to(second, { yPercent: 0, duration: 0.45 }, 0.25);
  press(50, 37, 0.8); open('paket', 1);
  press(66, 95, 1.8); open('odeme', 2);
  press(50, 95, 2.8); open('fis', 3);
  open('aski', 4, 'yPercent');
  open('isletme', 5);
  tl.to({}, { duration: 0.7 }, 5.3);

  let current = -1;
  const show = (time) => {
    const next = Math.min(steps.length - 1, Math.floor(time + 0.1));
    if (next === current) return;
    current = next;
    prev.setAttribute('aria-disabled', next === 0);
    forward.setAttribute('aria-disabled', next === steps.length - 1);
    steps.forEach((step, i) => {
      step.classList.toggle('on', i === next);
      step.querySelector('button').setAttribute('aria-current', i === next ? 'step' : 'false');
    });
  };

  const trigger = ScrollTrigger.create({
    trigger: tour, start: 'top top', end: 'bottom bottom', scrub: 0.4, animation: tl,
  });
  const goTo = (i) => {
    if (!steps[i]) return;
    const time = i ? i + 0.5 : 0;
    scrollTo({ top: trigger.start + (trigger.end - trigger.start) * (time / tl.duration()), behavior: 'smooth' });
  };
  steps.forEach((step, i) => {
    step.dataset.no = i + 1;
    const title = step.querySelector('h3');
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = title.textContent;
    title.replaceChildren(button);
    // Başlığa basınca tur o adımın sonuna gider; sunumda ileri geri atlamak için de kullanışlı.
    button.addEventListener('click', () => goTo(i));
  });
  // Telefonda yalnız etkin adım görünür; geçiş bu iki düğmeyle yapılır.
  const nav = document.createElement('div');
  nav.className = 'tour-nav';
  const [prev, forward] = [['Önceki', -1], ['Sonraki', 1]].map(([text, move]) => {
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = text;
    button.addEventListener('click', () => goTo(current + move));
    nav.append(button);
    return button;
  });
  tour.querySelector('.tour-steps').after(nav);
  show(0);
  tl.eventCallback('onUpdate', () => show(tl.time()));
})();
