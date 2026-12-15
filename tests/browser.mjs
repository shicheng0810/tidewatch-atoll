// Browser release smoke through the same public interface a student sees.
import { createServer } from 'node:http';
import { existsSync, readFileSync } from 'node:fs';
import { resolve, extname, basename } from 'node:path';
import { chromium } from 'playwright';

export async function session(use, prepare = null) {
  const mime = {
    '.js': 'text/javascript',
    '.html': 'text/html',
    '.png': 'image/png',
    '.wasm': 'application/wasm',
    '.pck': 'application/octet-stream',
  };
  const server = createServer((req, res) => {
    const name = basename(new URL(req.url, 'http://localhost/').pathname) || 'index.html';
    const file = resolve(process.env.TW_SITE || 'build/web', name);
    if (!mime[extname(name)] || !existsSync(file)) {
      res.writeHead(404);
      res.end();
      return;
    }
    res.setHeader('Content-Type', mime[extname(name)]);
    res.end(readFileSync(file));
  });
  await new Promise((done) => server.listen(0, '127.0.0.1', done));
  let browser;
  try {
    browser = await chromium.launch({
      headless: true,
      args: process.env.SOFT
        ? ['--use-angle=swiftshader', '--enable-unsafe-swiftshader']
        : ['--enable-gpu', '--use-angle=metal'],
    });
    const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
    const errors = [];
    page.on('pageerror', (e) => errors.push(e.message));
    page.on('console', (m) => {
      const line = m.text();
      if (m.type() === 'error' || /SCRIPT ERROR|SHADER ERROR|^ERROR/.test(line)) errors.push(line);
      if (!/.css/.test(line)) console.log(m.type(), line.slice(0, 280));
    });
    page.setDefaultTimeout(40000);
    async function wait(ms = 650) {
      await page.waitForTimeout(ms);
    }
    async function settle() {
      await page.locator('#status').waitFor({ state: 'hidden' });
      await wait(process.env.SOFT ? 3800 : 1750);
    }
    const click = async (x, y) => {
      await page.mouse.click(x * 0.8, y * 0.8);
      await wait(process.env.SOFT ? 1500 : 665);
    };
    if (prepare) await prepare(page);
    await page.goto('http://127.0.0.1:' + server.address().port + '/');
    await settle();
    await use({ page, browser, errors, click, wait, settle });
  } finally {
    await browser?.close();
    server.close();
  }
}
