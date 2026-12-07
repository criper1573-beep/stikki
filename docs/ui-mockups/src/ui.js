/* Стикки — прототип UI. Движок персонажей тот же, что на лендинге (/workspace/stikki/site/app.js),
   один requestAnimationFrame-цикл на всех. */
(() => {
  'use strict';
  const C = window.STIKKI_CHARS;
  const RM = window.matchMedia('(prefers-reduced-motion: reduce)');
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  const now = () => performance.now();
  const CFG = { boredAfter: 9000, sleepAfter: 20000, alertMs: 1900, happyMs: 900 };

  /* ---------- масштаб «экрана» 1440×852 ---------- */
  const fit = $('#fit'), stage = $('#stage');
  function rescale() {
    const s = Math.min(1, fit.clientWidth / 1440);
    stage.style.transform = 'scale(' + s + ')';
    fit.style.height = Math.round(852 * s) + 'px';
  }
  rescale(); window.addEventListener('resize', rescale);

  /* ---------- указатель ---------- */
  const ptr = { x: innerWidth / 2, y: innerHeight / 3, has: false, touch: false, touchT: 0 };
  let lastAct = now(), gState = 'idle';
  const act = () => { if (gState === 'sleepy') { gState = 'idle'; all.forEach((s) => s.visible && s.startle()); } lastAct = now(); };
  addEventListener('pointermove', (e) => { if (e.pointerType === 'touch') return; ptr.x = e.clientX; ptr.y = e.clientY; ptr.has = true; ptr.touch = false; act(); }, { passive: true });
  const onT = (e) => { const t = e.touches && e.touches[0]; if (!t) return; ptr.x = t.clientX; ptr.y = t.clientY; ptr.has = true; ptr.touch = true; ptr.touchT = now(); act(); };
  addEventListener('touchstart', onT, { passive: true });
  addEventListener('touchmove', onT, { passive: true });
  addEventListener('keydown', act); addEventListener('pointerdown', act, { passive: true });

  /* ---------- персонаж ---------- */
  const toCss = (t) => t.replace(/translate\(([-\d.]+) ([-\d.]+)\)/g, 'translate($1px,$2px)').replace(/rotate\(([-\d.]+)\)/g, 'rotate($1deg)').replace(/scale\(([-\d.]+) ([-\d.]+)\)/g, 'scale($1,$2)');
  const num = (el, a, d = 0) => { const v = el && parseFloat(el.getAttribute(a)); return isFinite(v) ? v : d; };
  const all = []; let seedN = 0;
  class Stk {
    constructor(el) {
      this.el = el; this.name = C[el.dataset.char] ? el.dataset.char : 'mochi'; this.seed = seedN++ * 1.7;
      el.innerHTML = '<span class="stk-hop"><span class="stk-br"><svg class="stk-svg" viewBox="0 0 512 512" aria-hidden="true" focusable="false"><g data-p="shadow"></g><g data-p="character"></g><g data-p="fx"></g></svg></span></span>';
      const svg = el.querySelector('svg'); [this.gSh, this.gC, this.gFx] = svg.children;
      this.emo = null; this.pin = null; this.hover = false; this.alertUntil = 0; this.happyUntil = 0; this.startleUntil = 0;
      this.lx = 0; this.ly = 0; this.wx = 9; this.wy = 9; this.lastB = 1; this.blinkAt = now() + 600 + Math.random() * 3000; this.blinkT = -1; this.visible = false;
      el.style.setProperty('--bd', (-Math.random() * 3.6).toFixed(2) + 's');
      this.setEmo('idle');
      const host = el.closest('button') || el;
      host.addEventListener('pointerenter', (e) => { if (e.pointerType !== 'touch') this.hover = true; });
      host.addEventListener('pointerleave', () => { this.hover = false; });
      all.push(this);
    }
    setChar(n) { if (!C[n] || n === this.name) return; this.name = n; this.el.dataset.char = n; const e = this.emo; this.emo = null; this.setEmo(e || 'idle'); this.anim('hop'); }
    setEmo(e) {
      if (e === this.emo) return;
      const d = C[this.name][e];
      this.gC.innerHTML = d.c; this.gC.style.transform = toCss(d.t); this.gSh.innerHTML = d.sh;
      this.gFx.setAttribute('transform', d.ft); this.gFx.innerHTML = d.fx; this.el.dataset.emo = e; this.emo = e;
      const q = (s) => this.gC.querySelector('[data-p="' + s + '"]');
      this.face = ['eyes', 'pupils', 'eyelids'].map(q).filter(Boolean); this.face2 = ['mouth', 'cheeks'].map(q).filter(Boolean);
      this.pup = [q('pupilL'), q('pupilR')].filter(Boolean);
      const eye = q('eyeL'), dot = q('pupilLDot'), p0 = this.pup[0];
      this.cy = p0 ? +p0.getAttribute('data-eye-center').split(' ')[1] : 256;
      const base = num(p0, 'data-max-travel', 5), er = num(eye, 'r'), sw = num(eye, 'stroke-width'), pr = num(dot, 'r');
      this.travel = er && pr ? Math.max(base, er - sw / 2 - pr + 3) : base * 1.6; this.dirty = true;
    }
    anim(c) { if (RM.matches) return; this.el.classList.remove('hop', 'startle', 'appear'); void this.el.offsetWidth; this.el.classList.add(c); clearTimeout(this.aT); this.aT = setTimeout(() => this.el.classList.remove(c), c === 'appear' ? 760 : 620); }
    hop() { this.happyUntil = now() + CFG.happyMs; this.anim('hop'); }
    notify() { this.alertUntil = now() + CFG.alertMs; this.anim('startle'); }
    startle() { this.startleUntil = now() + 650; this.anim('startle'); }
    want(t) {
      if (this.pin) return this.pin;
      if (t < this.alertUntil) return 'alert';
      if (this.hover || t < this.happyUntil) return 'happy';
      if (t < this.startleUntil) return 'alert';
      return gState;
    }
    tick(t, dt, r) {
      this.setEmo(this.want(t));
      const cx = r.left + r.width / 2, cy = r.top + r.height * (this.cy / 512);
      let tx, ty;
      const wx = Math.sin(t / 1700 + this.seed) * 0.55, wy = Math.cos(t / 2300 + this.seed) * 0.3;
      if (this.emo === 'sleepy') { tx = 0; ty = 0.3; }
      else if (!ptr.has || (ptr.touch && t - ptr.touchT > 1400)) { tx = wx; ty = wy; }
      else { const dx = ptr.x - cx, dy = ptr.y - cy, d = Math.hypot(dx, dy) || 1, k = Math.min(1, d / (r.width * 1.2 + 90)); tx = dx / d * k; ty = dy / d * k; }
      if (this.emo === 'bored') { tx *= 0.3; ty = ty * 0.3 + 0.2; }
      const a = RM.matches ? 1 : 1 - Math.exp(-dt * 0.009);
      this.lx += (tx - this.lx) * a; this.ly += (ty - this.ly) * a;
      let b = 1;
      if (!RM.matches && this.emo !== 'sleepy') {
        if (t > this.blinkAt) { this.blinkT = t; this.blinkAt = t + (Math.random() < 0.18 ? 280 : 2200 + Math.random() * 4200); }
        const bt = t - this.blinkT; if (this.blinkT > 0 && bt < 160) b = 1 - Math.sin(bt / 160 * Math.PI) * 0.92;
      }
      if (!this.dirty && Math.abs(this.lx - this.wx) < 0.004 && Math.abs(this.ly - this.wy) < 0.004 && b === this.lastB) return;
      this.dirty = false; this.wx = this.lx; this.wy = this.ly; this.lastB = b;
      const px = (this.lx * this.travel).toFixed(2), py = (this.ly * this.travel).toFixed(2);
      for (const p of this.pup) p.setAttribute('transform', 'translate(' + px + ' ' + py + ')');
      const bl = b < 1 ? ' translate(0 ' + this.cy + ') scale(1 ' + b.toFixed(3) + ') translate(0 ' + (-this.cy) + ')' : '';
      const f1 = 'translate(' + (this.lx * 7).toFixed(2) + ' ' + (this.ly * 5).toFixed(2) + ')' + bl;
      for (const g of this.face) g.setAttribute('transform', f1);
      const f2 = 'translate(' + (this.lx * 5).toFixed(2) + ' ' + (this.ly * 3.5).toFixed(2) + ')';
      for (const g of this.face2) g.setAttribute('transform', f2);
    }
  }
  const by = new Map();
  for (const el of $$('.stk[data-char]')) by.set(el, new Stk(el));
  const S = (sel) => by.get(typeof sel === 'string' ? $(sel) : sel);

  let lastT = now();
  function loop(t) {
    const dt = Math.min(t - lastT, 64); lastT = t;
    const idle = t - lastAct;
    const ns = idle > CFG.sleepAfter ? 'sleepy' : idle > CFG.boredAfter ? 'bored' : 'idle';
    if (ns !== gState && !(gState === 'sleepy' && ns !== 'idle')) gState = ns;
    const vis = all.filter((s) => s.el.offsetParent !== null);
    for (const s of all) s.visible = false;
    const rs = vis.map((s) => s.el.getBoundingClientRect());
    vis.forEach((s, i) => { s.visible = true; s.tick(t, dt, rs[i]); });
    if (anim.playing) anim.step(t);
    requestAnimationFrame(loop);
  }

  /* ---------- экраны ---------- */
  const tabs = $$('.pnav-tabs button');
  let cur = 0;
  function go(n) {
    n = clamp(+n || 1, 1, 6);
    for (const s of $$('.scr')) s.classList.toggle('is-on', +s.dataset.s === n);
    for (const b of tabs) b.setAttribute('aria-selected', +b.dataset.go === n);
    $('#mbStikki').classList.toggle('is-on', n === 3 && !$('#mbMenu').hidden);
    if (history.replaceState) history.replaceState(null, '', '#s' + n);
    if (n === 1 && cur !== 1) S('#obMochi .stk').anim('appear');
    if (n === 6) anim.render(anim.T);
    cur = n;
    for (const s of all) s.dirty = true;
  }
  document.addEventListener('click', (e) => { const g = e.target.closest('[data-go]'); if (g) { e.preventDefault(); go(g.dataset.go); } });
  addEventListener('keydown', (e) => { if (e.target.closest('input,select')) return; if (/^[1-6]$/.test(e.key) && !e.metaKey && !e.ctrlKey && !e.altKey && !hk.wait) go(e.key); });

  const clock = $('#clock'); const tc = () => { const d = new Date(); clock.textContent = d.getHours() + ':' + String(d.getMinutes()).padStart(2, '0'); }; tc(); setInterval(tc, 20000);

  const press = (group, btn) => { for (const b of $$('button', group)) b.setAttribute('aria-pressed', b === btn); };

  /* ---------- 1. онбординг ---------- */
  const OB = [
    null,
    ['Привет! Я Mochi', 'Стикки оживляет рабочий стол: персонажи открывают программы, папки и ссылки и реагируют на вас.', 'Шаг 1 из 4, до 10 с'],
    ['Для чего вам Стикки?', 'Выберите главное. Остальное можно включить потом в настройках.', 'Шаг 2 из 4, около 10 с'],
    ['Добавьте первый ярлык', 'Выберите, что Mochi будет открывать по клику.', 'Шаг 3 из 4, до 30 с'],
    ['Готово, кликните по Mochi', 'Так работает каждый стикер. Уведомления и доступы подключим позже, когда понадобятся.', 'Шаг 4 из 4, до 60 с']
  ];
  let ob = 1, obApp = '';
  const obMochi = S('#obMochi .stk');
  function obSet(n) {
    ob = clamp(n, 1, 4);
    const [t, l, k] = OB[ob];
    $('#obTitle').textContent = t; $('#obLead').textContent = l; $('#obK').textContent = k;
    for (const d of $$('[data-ob]')) d.hidden = +d.dataset.ob !== ob;
    for (const b of $$('#obTl button')) { const s = +b.dataset.step; b.toggleAttribute('aria-current', s === ob); if (s === ob) b.setAttribute('aria-current', 'step'); b.classList.toggle('is-past', s < ob); }
    $('#obBack').disabled = ob === 1;
    $('#obNext').textContent = ob === 4 ? 'Начать' : 'Дальше';
    $('#obRing').hidden = ob !== 3;
    $('#obHint').textContent = ob === 1 ? 'Подвигайте мышью: Mochi следит за курсором' : ob === 3 ? 'Сюда можно перетащить программу, папку или ссылку' : ob === 4 ? 'Кликните по Mochi' : '';
    if (ob >= 3 && !obApp && ob === 4) { obApp = 'Telegram'; }
    $('#obLabel').hidden = !obApp; $('#obLabel').textContent = obApp; $('#obApp').textContent = obApp || 'программу';
    $('#obToast').hidden = true;
  }
  $('#obNext').addEventListener('click', () => { if (ob === 4) { go(2); return; } obSet(ob + 1); });
  $('#obBack').addEventListener('click', () => obSet(ob - 1));
  $('#obSkip').addEventListener('click', () => go(3));
  for (const b of $$('#obTl button')) b.addEventListener('click', () => obSet(+b.dataset.step));
  for (const b of $$('[data-ob="2"] .goal button')) b.addEventListener('click', () => press(b.parentElement, b));
  for (const b of $$('[data-ob="3"] .apps button')) b.addEventListener('click', () => { press(b.parentElement, b); obApp = b.dataset.app; $('#obLabel').hidden = false; $('#obLabel').textContent = obApp; obMochi.hop(); });
  $('#obMochi').addEventListener('click', () => {
    obMochi.hop();
    if (ob === 4) { const t = $('#obToast'); t.querySelector('b').textContent = (obApp || 'Telegram') + ' открыт'; t.hidden = false; }
  });

  /* ---------- 2. новый стикер ---------- */
  const nsStk = S('#nsStk');
  for (const b of $$('.chars button')) b.addEventListener('click', () => { press(b.parentElement, b); nsStk.setChar(b.dataset.char); });
  for (const b of $$('[data-tg]')) b.addEventListener('click', () => {
    press(b.parentElement, b);
    for (const p of $$('[data-pane]')) p.hidden = p.dataset.pane !== b.dataset.tg;
    $('#nsLabel').textContent = b.dataset.tg === 'folder' ? 'Проекты' : b.dataset.tg === 'link' ? ($('#nsCap').value || 'Ссылка') : ($('[data-pane="app"] .apps [aria-pressed="true"]') || {}).dataset.name;
  });
  for (const b of $$('[data-pane="app"] .apps button')) b.addEventListener('click', () => { press(b.parentElement, b); $('#nsLabel').textContent = b.dataset.name; });
  $('#nsCap').addEventListener('input', (e) => { $('#nsLabel').textContent = e.target.value || 'Ссылка'; });
  $('#nsSearch').addEventListener('input', (e) => { const q = e.target.value.trim().toLowerCase(); for (const b of $$('[data-pane="app"] .apps button')) b.hidden = q && !b.dataset.name.toLowerCase().includes(q); });
  $('#nsCreate').addEventListener('click', () => nsStk.hop());

  /* ---------- 3. меню ---------- */
  const mb = $('#mbMenu');
  $('#mbStikki').addEventListener('click', () => { if (cur !== 3) { go(3); mb.hidden = false; } else mb.hidden = !mb.hidden; $('#mbStikki').classList.toggle('is-on', !mb.hidden && cur === 3); });
  let hidden = false;
  $('#miHide').addEventListener('click', () => { hidden = !hidden; for (const d of $$('[data-s="3"] .dst')) d.classList.toggle('is-hidden', hidden); $('#miHideT').textContent = hidden ? 'Показать всех' : 'Спрятать всех'; });
  for (const m of $$('[data-chk]')) m.addEventListener('click', () => { const on = m.getAttribute('aria-checked') !== 'true'; m.setAttribute('aria-checked', on); m.querySelector('.chk').textContent = on ? '✓' : ''; });
  for (const d of $$('[data-s="3"] .dst')) {
    d.addEventListener('click', () => S(d.querySelector('.stk')).hop());
    d.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      const ctx = $('#ctxMenu'); const sub = $('.m-ctx-sub');
      const l = d.offsetLeft + d.offsetWidth + 6, t = d.offsetTop + 20;
      ctx.style.left = l + 'px'; ctx.style.top = t + 'px'; sub.style.left = (l + 226) + 'px'; sub.style.top = (t + 60) + 'px';
      for (const x of $$('.dst-sel')) x.remove();
      d.insertAdjacentHTML('beforeend', '<span class="dst-sel" aria-hidden="true"></span>');
      const name = d.dataset.ctx; ctx.querySelector('.mh').textContent = name.charAt(0).toUpperCase() + name.slice(1) + ' · ' + d.querySelector('.dst-l').textContent;
    });
  }

  /* ---------- 4. Pro ---------- */
  for (const b of $$('.plans button')) b.addEventListener('click', () => {
    press(b.parentElement, b);
    const ext = b.dataset.plan === '1490';
    $('#proSum').textContent = ext ? '1 490 ₽' : '990 ₽';
    $('#payBtn').textContent = ext ? 'Оплатить 1 490 ₽' : 'Оплатить 990 ₽';
    $('#proExtra').hidden = !ext;
  });
  for (const b of $$('.pay button')) b.addEventListener('click', () => press(b.parentElement, b));
  $('#payBtn').addEventListener('click', () => { $('#payMsg').hidden = false; });

  /* ---------- 5. настройки ---------- */
  for (const t of $$('.tog')) t.addEventListener('click', () => { if (t.disabled || t.id === 'axTog') return; t.setAttribute('aria-checked', t.getAttribute('aria-checked') !== 'true'); });
  const axTog = $('#axTog'), axBox = $('#axBox');
  axTog.addEventListener('click', () => {
    const on = axTog.getAttribute('aria-checked') !== 'true';
    axTog.setAttribute('aria-checked', on); axBox.hidden = !on;
    if (on) setTimeout(() => S('#axStk').notify(), 60);
  });
  $('#axNo').addEventListener('click', () => { axTog.setAttribute('aria-checked', 'false'); axBox.hidden = true; });
  $('#axOpen').addEventListener('click', (e) => { e.target.textContent = 'В макете не открывается'; });
  for (const b of $$('[data-jump]')) b.addEventListener('click', () => {
    for (const x of $$('.set-side button')) x.removeAttribute('aria-current');
    b.setAttribute('aria-current', 'true');
    const el = document.getElementById(b.dataset.jump), m = $('#setMain');
    m.scrollTo({ top: Math.max(0, el.offsetTop - m.offsetTop - 18), behavior: RM.matches ? 'auto' : 'smooth' });
  });
  const hk = { wait: false };
  $('#hkBtn').addEventListener('click', () => { hk.wait = true; $('#hkKbd').textContent = 'Нажмите сочетание…'; });
  addEventListener('keydown', (e) => {
    if (!hk.wait) return;
    if (['Shift', 'Control', 'Alt', 'Meta'].includes(e.key)) return;
    e.preventDefault();
    const k = (e.ctrlKey ? '⌃' : '') + (e.altKey ? '⌥' : '') + (e.shiftKey ? '⇧' : '') + (e.metaKey ? '⌘' : '') + (e.code.startsWith('Key') ? e.code.slice(3) : e.key.toUpperCase());
    $('#hkKbd').textContent = k; hk.wait = false;
  });

  /* ---------- 6. анимация открытия ---------- */
  const anPath = $('#anPath'), plane = $('#anPlane'), win = $('#anWin'), trail = $('#anTrail'), anStk = S('#anStk');
  const L = anPath.getTotalLength();
  const ease = (x) => x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
  const seg = (t, a, b) => clamp((t - a) / (b - a), 0, 1);
  const K = [0, 350, 560, 1200, 1460, 1760, 2000]; // границы кадров, мс
  const anim = {
    T: 2000, playing: false, t0: 0, mode: 'plane', hopped: false,
    render(t) {
      this.T = t;
      const k = t >= K[5] ? 5 : t >= K[4] ? 4 : t >= K[3] ? 3 : t >= K[2] ? 2 : t >= K[1] ? 1 : 0;
      $$('#anSteps li').forEach((li, i) => li.classList.toggle('is-on', i === k));
      if (this.mode !== 'plane') { plane.style.opacity = 0; trail.classList.remove('is-on'); win.style.opacity = t > 400 ? 1 : 0; win.style.transform = 'none'; return; }
      // замах
      const wind = seg(t, 0, K[1]);
      anStk.el.style.transform = t < K[2] ? 'rotate(' + (-7 * Math.sin(wind * Math.PI / 2)) + 'deg) translateX(' + (-5 * wind) + 'px)' : '';
      anStk.pin = t < K[5] && t > 0 ? (t < K[2] ? 'happy' : 'happy') : null;
      // путь
      const p = t < K[1] ? 0 : t < K[2] ? 0.14 * ease(seg(t, K[1], K[2])) : t < K[3] ? 0.14 + 0.7 * ease(seg(t, K[2], K[3])) : 0.84 + 0.16 * seg(t, K[3], K[4]);
      const at = anPath.getPointAtLength(p * L), nx = anPath.getPointAtLength(Math.min(L, p * L + 2));
      const ang = t < K[1] ? -28 : Math.atan2(nx.y - at.y, nx.x - at.x) * 180 / Math.PI + 18;
      let sc = 1 + 0.35 * seg(t, K[3], K[4]), op = t < K[1] ? wind : 1;
      const unf = seg(t, K[4], K[5]);
      if (t >= K[4]) { op = 1 - unf; sc = 1.35 + unf * 1.5; }
      plane.style.opacity = op.toFixed(3);
      plane.style.transform = 'translate(' + (at.x - 23) + 'px,' + (at.y - 15) + 'px) rotate(' + ang.toFixed(1) + 'deg) scale(' + sc.toFixed(3) + ')';
      trail.classList.toggle('is-on', t >= K[2] && t < K[5]);
      trail.style.setProperty('stroke-dashoffset', 0);
      const w = ease(unf);
      win.style.opacity = t >= K[4] ? Math.min(1, unf * 1.6).toFixed(3) : 0;
      win.style.transform = 'scale(' + (0.12 + 0.88 * w).toFixed(3) + ')';
      if (t >= K[1] && !this.hopped && this.playing) { anStk.anim('hop'); this.hopped = true; }
    },
    play() {
      if (RM.matches || this.mode === 'none') { this.render(2000); return; }
      if (this.mode === 'hop') { anStk.hop(); this.render(0); setTimeout(() => this.render(2000), 420); return; }
      this.playing = true; this.hopped = false; this.t0 = now();
    },
    step(t) { const e = t - this.t0; this.render(Math.min(e, 2000)); if (e >= 2000) { this.playing = false; anStk.pin = null; } }
  };
  $('#anPlay').addEventListener('click', () => anim.play());
  $('#anChar').addEventListener('click', () => anim.play());
  for (const b of $$('[data-an]')) b.addEventListener('click', () => { press(b.parentElement, b); anim.mode = b.dataset.an; anim.render(0); });

  /* подсказка макета */
  const hint = $('#phint');
  try { if (sessionStorage.getItem('stk-hint') === 'off' && hint) hint.hidden = true; } catch (e) {}
  if ($('#phintX')) $('#phintX').addEventListener('click', () => {
    hint.hidden = true;
    try { sessionStorage.setItem('stk-hint', 'off'); } catch (e) {}
  });

  /* старт */
  obSet(1);
  const h = /^#s([1-6])/.exec(location.hash);
  go(h ? h[1] : 1);
  anim.render(2000);
  requestAnimationFrame(loop);
  window.__ui = { go, obSet, anim, all, state: () => gState, ax: () => axTog.click() };
})();
