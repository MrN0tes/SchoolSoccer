const { chromium } = require('playwright');
(async () => {
  const dir = process.argv[2];
  const fs = require('fs');
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1100, height: 780 } });
  for (const f of fs.readdirSync(dir).filter(f => f.endsWith('.html'))) {
    await p.goto('file://' + dir + '/' + f);
    await p.waitForTimeout(800);
    await p.screenshot({ path: dir + '/' + f.replace('.html', '.png') });
  }
  await b.close();
})();
