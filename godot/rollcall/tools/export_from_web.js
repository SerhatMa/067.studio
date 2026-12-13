// Exports character parts (PNG), rig pivots, animation data, game data and scene backdrops from the web build
// into the Godot project. usage: node godot_export.js <godot project dir>
const { chromium } = require('/opt/npm-tools/node_modules/playwright');
const fs = require('fs'), path = require('path');
const OUT = process.argv[2], K = 4, OX = 40, OY = 40; // K px per sprite unit
(async () => {
  const b = await chromium.launch({ channel: 'chrome', args: ['--no-sandbox'] });
  const page = await b.newPage({ viewport: { width: 700, height: 800 }, deviceScaleFactor: 1 });
  page.on('pageerror', e => console.log('PAGEERROR', e.message));
  await page.route('**/*', r => r.request().url().startsWith('file:') ? r.continue() : r.abort());
  await page.goto('file:///home/claude/out/test/index.html'); await page.waitForTimeout(400);
  // ---- data ----
  const data = await page.evaluate(() => { const T = window.__T, H = {}; for (const [k, v] of Object.entries(T.H)) H[k] = v;
    return { heroes: H, combos: T.CB, anims: T.HA, generic_anims: T.AK, attack_style: T.AST, scenes: Object.fromEntries(Object.entries(T.SCN).map(([k, v]) => [k, v.n])) } });
  data.order = ['n1', 'n2', 'n3', 'n4', 'n5', 'n6', '3k', '4k', 'fh', 'ss', 'ls', 'yz', 'ch'];
  data.start_deck = ['knight', 'archer', 'bomber', 'cleric', 'assassin', 'deuce'];
  data.ai_weights = { gambler: 70, assassin: 65, golem: 55, archer: 55, bomber: 55, lancer: 55, cleric: 50, knight: 50, berserker: 50, deuce: 45, frost: 45, fife: 45, trey: 40, sexton: 40, hexer: 40, pyro: 40, morrigan: 35, jinx: 35 };
  data.projectile = { archer: 'arrow', bomber: 'bomb', frost: 'ice', gambler: 'coin', cleric: 'heal', hexer: 'hex', pyro: 'fire', jinx: 'card', morrigan: 'dark', fife: 'note' };
  data.rivals = ['Baron Vex', 'Old Marta', 'Pip the Fence', 'Dame Corvina', 'Rusty Hal', 'The Twins'];
  // ---- stage for capture ----
  await page.evaluate(([K, OX, OY]) => { document.body.innerHTML = `<div id="cap" class="still" style="position:fixed;left:${OX}px;top:${OY}px;width:${112 * K}px;height:${136 * K}px;--ol:#24121c"></div>`; document.documentElement.style.background = 'transparent'; document.body.style.background = 'transparent';
    const st = document.createElement('style'); st.textContent = '#cap .spr *{animation:none!important}#cap svg{width:100%;height:100%;display:block;overflow:visible}'; document.head.appendChild(st) }, [K, OX, OY]);
  const rigs = {}; const ids = Object.keys(data.heroes);
  for (const id of ids) {
    const dir = path.join(OUT, 'art/chars', id); fs.mkdirSync(dir, { recursive: true });
    const info = await page.evaluate(id => { const T = window.__T, cap = document.querySelector('#cap'); cap.innerHTML = T.P(id, 1); const svg = cap.querySelector('svg'), wrap = svg.firstElementChild; let s = 1; const tr = wrap.getAttribute('transform'); if (tr) { s = +/scale\(([\d.]+)\)/.exec(tr)[1]; wrap.removeAttribute('transform') }
      const org = el => { const m = /transform-origin:\s*([\d.-]+)px\s+([\d.-]+)px/.exec(el.getAttribute('style') || ''); return m ? [+m[1], +m[2]] : null };
      const q = s => svg.querySelector(s), parts = {}, piv = { rig: [50, 108], up: [50, 92], head: [50, 58] };
      const tag = (el, name) => { if (el) { el.setAttribute('data-part', name); parts[name] = 1 } };
      piv.leg_l = org(q('.leg.l')); piv.leg_r = org(q('.leg.r')); tag(q('.leg.l'), 'leg_l'); tag(q('.leg.r'), 'leg_r'); tag(q('.bk'), 'bk'); tag(q('.torso'), 'torso'); tag(q('.head'), 'head');
      for (const [cls, nm] of [['.arm.b', 'arm_b'], ['.arm.f', 'arm_f']]) { const a = q(cls); piv[nm] = org(a); const c = [...a.children]; if (c.length < 4) continue; tag(c[0], nm + '_up_ink'); tag(c[1], nm + '_fa_ink'); tag(c[2], nm + '_up_fill'); tag(c[3], nm + '_fa_fill'); piv[nm + '_elbow'] = org(c[3]); const wr = c[3].querySelector('.wr'); tag(wr, nm + '_wr'); piv[nm + '_hand'] = org(wr) }
      return { s, piv, parts: Object.keys(parts) } }, id);
    const rig = { scale: info.s, pivots: info.piv, parts: {} };
    for (const name of info.parts) {
      const box = await page.evaluate(([name, K, OX, OY]) => { const svg = document.querySelector('#cap svg'); svg.querySelectorAll('[data-part]').forEach(e => e.style.visibility = 'hidden'); const el = svg.querySelector(`[data-part="${name}"]`); el.style.visibility = 'visible';
        if (name.endsWith('_fa_fill')) { const w = el.querySelector('.wr'); if (w) w.style.visibility = 'hidden' }
        // the union of every drawn child, padded for strokes
        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9; const all = [el, ...el.querySelectorAll('*')].filter(e => e.getBBox && !(name.endsWith('_fa_fill') && e.closest('.wr')) && getComputedStyle(e).display !== 'none');
        for (const e of all) { if (e.children.length) continue; const r = e.getBoundingClientRect(); if (!r.width && !r.height) continue; x0 = Math.min(x0, r.left); y0 = Math.min(y0, r.top); x1 = Math.max(x1, r.right); y1 = Math.max(y1, r.bottom) }
        if (x1 < x0) return null; const pad = 8 * K; x0 = Math.floor(x0 - pad); y0 = Math.floor(y0 - pad); x1 = Math.ceil(x1 + pad); y1 = Math.ceil(y1 + pad);
        return { clip: { x: x0, y: y0, width: x1 - x0, height: y1 - y0 }, u: [(x0 - OX) / K - 6, (y0 - OY) / K - 16, (x1 - x0) / K, (y1 - y0) / K] } }, [name, K, OX, OY]);
      if (!box) continue; const c = box.clip; if (c.x < 0 || c.y < 0) { c.x = Math.max(0, c.x); c.y = Math.max(0, c.y) }
      await page.screenshot({ path: path.join(dir, name + '.png'), clip: c, omitBackground: true });
      rig.parts[name] = box.u.map(v => +v.toFixed(2));
    }
    // whole-body card art and round portrait
    await page.evaluate(id => { const cap = document.querySelector('#cap'); cap.innerHTML = window.__T.P(id, 1) }, id);
    await page.screenshot({ path: path.join(dir, 'full.png'), clip: { x: OX, y: OY, width: 112 * K, height: 136 * K }, omitBackground: true });
    rigs[id] = rig;
  }
  data.rigs = rigs; data.px_per_unit = K;
  fs.mkdirSync(path.join(OUT, 'data'), { recursive: true }); fs.writeFileSync(path.join(OUT, 'data/game.json'), JSON.stringify(data));
  // ---- scene backdrops (the arena floor with its props, no units) ----
  await page.goto('file:///home/claude/out/test/index.html'); await page.setViewportSize({ width: 390, height: 844 }); await page.waitForTimeout(500);
  fs.mkdirSync(path.join(OUT, 'art/scenes'), { recursive: true });
  for (const sc of Object.keys(data.scenes)) {
    await page.evaluate(sc => { const T = window.__T; document.querySelector('#title').classList.add('hide'); const sp = document.querySelector('#splash'); if (sp) sp.remove(); T.newGame('ai'); T.setScene(sc); T.refreshBoard(); document.querySelector('#tray').style.display = 'none'; document.querySelector('#hud').style.visibility = 'hidden';
      const st = document.createElement('style'); st.textContent = '#scn .amb,#scn .fog{display:none}.lv{animation:none!important}#mute{display:none!important}'; document.head.appendChild(st) }, sc);
    await page.waitForTimeout(350); const r = await page.evaluate(() => { const b = document.querySelector('#arena').getBoundingClientRect(); return { x: b.left, y: b.top, width: b.width, height: b.height } });
    await page.screenshot({ path: path.join(OUT, 'art/scenes', sc + '.png'), clip: r });
    if (sc === 'glade') console.log('scene size', r.width, r.height);
  }
  console.log('chars', ids.length, 'parts', Object.values(rigs).reduce((a, r) => a + Object.keys(r.parts).length, 0)); await b.close();
})();
