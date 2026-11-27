/**
 * End-to-end kiosk -> LiveKit Cloud -> voice agent check.
 *
 * Uses Chrome's fake microphone/camera so no hardware is needed. The face-presence
 * sidecar is stubbed to "face present" so the kiosk arms its voice gate. The intro video
 * is ended programmatically, then the script waits for the agent to join and speak.
 *
 * Run from F:\voicehire:
 *   node scripts/kiosk-livekit-test.mjs
 */

import puppeteer from 'puppeteer-core';
import { readFileSync, existsSync } from 'node:fs';

const KIOSK_URL = process.env.KIOSK_URL ?? 'http://localhost:5173';
const CHROME = [
  process.env.CHROME_PATH,
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  'C:/Program Files/Microsoft/Edge/Application/msedge.exe',
].filter(Boolean).find((p) => existsSync(p));

if (!CHROME) {
  console.error('No Chrome/Edge found. Set CHROME_PATH.');
  process.exit(1);
}

const browser = await puppeteer.launch({
  executablePath: CHROME,
  headless: 'new',
  protocolTimeout: 120000,
  args: [
    '--no-sandbox',
    '--disable-dev-shm-usage',
    '--use-fake-ui-for-media-stream',
    '--use-fake-device-for-media-stream',
    '--autoplay-policy=no-user-gesture-required',
    '--enable-features=WebRtcHideLocalIpsWithMdns',
  ],
});

const page = await browser.newPage();
await page.setViewport({ width: 1280, height: 800 });

// Pretend the local face-presence sidecar sees a candidate.
await page.setRequestInterception(true);
page.on('request', (request) => {
  if (request.url().startsWith('http://localhost:8090/presence')) {
    request.respond({
      status: 200,
      contentType: 'application/json',
      body: JSON.stringify({ face: true, count: 1 }),
    });
  } else {
    request.continue();
  }
});

page.on('console', (msg) => {
  const text = msg.text();
  if (/livekit|voice|error|failed|connect/i.test(text)) {
    console.log(`[browser:${msg.type()}] ${text.slice(0, 300)}`);
  }
});
page.on('pageerror', (err) => console.log(`[browser:error] ${err.message}`));
page.on('requestfailed', (req) => {
  const url = req.url();
  if (url.startsWith('http://localhost:8090/presence')) return;
  console.log(`[requestfailed] ${req.failure()?.errorText ?? '?'} ${url.slice(0, 160)}`);
});

console.log('KIOSK -> LIVEKIT CLOUD TEST');
console.log('---------------------------');
await page.goto(KIOSK_URL, { waitUntil: 'networkidle2', timeout: 60000 });
await new Promise((r) => setTimeout(r, 2000));

// End the intro video without waiting for its real duration.
await page.evaluate(() => {
  const video = document.querySelector('video');
  if (video) {
    video.muted = true;
    video.dispatchEvent(new Event('ended'));
  }
});
console.log('intro ended');

// Wait for the voice screen / connection.
await new Promise((r) => setTimeout(r, 12000));

const text = await page.evaluate(() => document.body.innerText);
console.log('--- screen text ---');
console.log(text.replace(/\s+/g, ' ').slice(0, 600));

await page.screenshot({ path: 'F:/vhtemp/opencode/kiosk-livekit.png', fullPage: false });
console.log('screenshot: F:/vhtemp/opencode/kiosk-livekit.png');

// Report the most recent agent activity.
const logPath = 'F:/voicehire/agent.log';
if (existsSync(logPath)) {
  const lines = readFileSync(logPath, 'utf8').split(/\r?\n/);
  const interesting = lines.filter((l) =>
    /received job request|say done|registered worker|error in entry|assignment for job/i.test(l),
  );
  console.log('--- agent.log (last 12 interesting lines) ---');
  for (const line of interesting.slice(-12)) console.log(line.slice(0, 220));
}

await browser.close();
