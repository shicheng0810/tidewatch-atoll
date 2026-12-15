// Fresh Playwright browsers. File-based materials also use offlineContext below.
import { chromium, firefox, webkit } from 'playwright';
import assert from 'node:assert/strict';

const engines = { chromium, firefox, webkit };
export const engine = process.env.QA_BROWSER || 'chromium';
assert.ok(Object.hasOwn(engines, engine), 'Expected chromium, firefox or webkit');
export const suffix = engine === 'chromium' ? '' : '-' + engine;
export async function openBrowser(options = {}) {
  const browser = await engines[engine].launch({
    ...(engine === 'chromium' ? options : {}),
    executablePath: process.env.QA_BROWSER_PATH || undefined,
  });
  console.log(engine, browser.version());
  return browser;
}

export async function offlineContext(browser, options) {
  // Playwright WebKit also blocks file URLs with the offline flag. Filter
  // network requests separately there. Each test fails on remote traffic.
  const context = await browser.newContext({
    ...options,
    offline: engine !== 'webkit',
    serviceWorkers: 'block',
  });
  await context.route(/^https?:/i, (route) => route.abort('internetdisconnected'));
  return context;
}
