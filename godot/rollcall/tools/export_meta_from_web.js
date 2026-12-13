// Exports the meta-game tables (arenas, quests, pass, ranked, endless) for the Godot port.
const { chromium } = require('/opt/npm-tools/node_modules/playwright'); const fs = require('fs');
(async () => { const b = await chromium.launch({ channel: 'chrome', args: ['--no-sandbox'] }); const p = await b.newPage();
  await p.route('**/*', r => r.request().url().startsWith('file:') ? r.continue() : r.abort());
  await p.goto('file:///home/claude/out/test/index.html'); await p.waitForTimeout(400);
  const m = await p.evaluate(() => JSON.parse(JSON.stringify(window.__T.META)));
  fs.writeFileSync(process.argv[2], JSON.stringify(m)); console.log(Object.keys(m).join(' ')); await b.close() })();
