import { createSession } from './session.mjs';

const api = createSession();
const el = id => document.getElementById(id);
const say = message => { el('status').textContent = message; };
const categories = { BAKERY: 'Fırın', MARKET: 'Market', CAFE: 'Kafe', RESTAURANT: 'Restoran' };
let cursor, selected, idle;
let busy = false;
let revision = 0;

function clearRows() {
  cursor = selected = null;
  el('applications').replaceChildren();
  el('detail').hidden = true;
  el('name').textContent = el('address').textContent = '';
  el('next').hidden = true;
}

function logout() {
  revision++;
  clearTimeout(idle);
  api.clear();
  clearRows();
  el('login').reset();
  el('identity').disabled = false;
  el('verify').hidden = el('restart').hidden = el('code').disabled = true;
  el('submit').textContent = 'Kod gönder';
  el('panel').hidden = true;
  el('login').hidden = false;
  say('Yönetici hesabınızla giriş yapın.');
}

async function run(task) {
  if (busy) return;
  busy = true;
  const version = revision;
  const controls = document.querySelectorAll('button:not(#logout),input:enabled');
  controls.forEach(node => { node.disabled = true; });
  say('İşlem sürüyor…');
  try {
    await task();
  } catch (error) {
    if (version !== revision) return;
    const code = error.message;
    if (['401', '403'].includes(code)) logout();
    say(({ 401: 'Kod veya oturum geçersiz. Yeniden giriş yapın.',
      403: 'Doğrulanmış yönetici hesabı gerekli.', 429: 'Lütfen bekleyip tekrar deneyin.',
      400: 'Bilgileri ve giriş kodunu kontrol edin.' })[code] ||
      'İşlem doğrulanamadı. Devam etmeden önce listeyi yenileyin veya tekrar giriş yapın.');
  } finally {
    busy = false;
    controls.forEach(node => { node.disabled = false; });
    el('identity').disabled = !el('verify').hidden;
    el('code').disabled = el('verify').hidden;
  }
}

async function load(after, prefix = '') {
  clearRows();
  const version = revision;
  const page = await api.list(after);
  if (version !== revision) return;
  cursor = page.nextCursor;
  el('next').hidden = !cursor;
  for (const item of page.items) {
    const row = el('applications').insertRow();
    const button = document.createElement('button');
    button.textContent = item.name;
    button.onclick = () => {
      selected = item;
      el('name').textContent = item.name;
      el('address').textContent = item.address;
      el('detail').hidden = false;
      el('approve').focus();
    };
    row.insertCell().append(button);
    row.insertCell().textContent = categories[item.category] || item.category;
    row.insertCell().textContent = item.address;
  }
  say(prefix + (page.items.length ? 'Bu sayfadaki başvuru sayısı ' + page.items.length : 'Bekleyen başvuru yok.'));
}

function decide(choice) {
  if (!selected || busy) return;
  const action = choice === 'APPROVED' ? 'onaylamak' : 'reddetmek';
  if (!confirm(selected.name + ' başvurusunu ' + action + ' istiyor musunuz? Bu karar geri alınamaz.')) return;
  const id = selected.id;
  run(async () => {
    clearRows();
    try {
      await api.decide(id, choice);
    } catch (error) {
      if (!['404', '409'].includes(error.message)) throw error;
      return load(null, 'Başvuru artık beklemede değil. ');
    }
    return load(null, 'Karar kaydedildi. ');
  });
}

el('login').onsubmit = event => {
  event.preventDefault();
  const identity = el('identity').value;
  const verifying = !el('verify').hidden;
  run(async () => {
    if (!verifying) {
      await api.send(identity);
      el('verify').hidden = el('restart').hidden = false;
      el('submit').textContent = 'Giriş yap';
      return say('Hesabınıza gönderilen altı haneli kodu girin.');
    }
    const code = el('code').value;
    el('code').value = '';
    await api.verify(identity, code);
    el('login').reset();
    el('login').hidden = true;
    el('panel').hidden = false;
    idle = setTimeout(logout, 10 * 60 * 1000);
    await load();
  });
};
el('approve').onclick = () => decide('APPROVED');
el('reject').onclick = () => decide('REJECTED');
el('restart').onclick = el('logout').onclick = logout;
el('reload').onclick = () => run(() => load());
el('next').onclick = () => run(() => load(cursor));
window.addEventListener('pagehide', logout);
