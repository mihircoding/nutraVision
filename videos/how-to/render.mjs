// Draws page.html frame by frame in Chrome and makes build/how-to.mp4 and build/how-to-poster.jpg.
//   node render.mjs                 the video
//   node render.mjs 12.5 40 …       only these moments, as build/still-<t>.jpg
import { spawn, execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync, mkdirSync, rmSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { chromium } from 'playwright-core';

const here = import.meta.dirname, build = join(here, 'build'), FPS = 30, WORKERS = 4;
const timeline = JSON.parse(readFileSync(join(build, 'timeline.json')));
const lucide = join(dirname(createRequire(import.meta.url).resolve('lucide-static/package.json')), 'icons');
const names = new Set([...readFileSync(join(here, 'screens.js'), 'utf8').matchAll(/'([a-z]+(?:-[a-z]+)*)'/g)].map((m) => m[1]));
const icons = {};
for (const name of names) try { icons[name] = readFileSync(join(lucide, `${name}.svg`), 'utf8').replace(/<!--.*?-->/s, ''); } catch {}
writeFileSync(join(here, 'icons.js'), `window.ICONS = ${JSON.stringify(icons)};`);

const browser = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome', args: ['--allow-file-access-from-files'] });
const open = async () => {
  const page = await browser.newPage({ viewport: { width: 1080, height: 1920 } });
  page.on('pageerror', (e) => { console.error(e); process.exit(1); });
  await page.goto(`file://${here}/page.html`);
  await page.evaluate((t) => window.setup(t), timeline);
  return page;
};
const shot = async (page, t, quality = 95) => {
  await page.evaluate((x) => window.draw(x), t);
  return page.screenshot({ type: 'jpeg', quality });
};
const ff = (args) => execFileSync('ffmpeg', ['-v', 'error', '-y', ...args], { stdio: 'inherit' });

const moments = process.argv.slice(2).map(Number);
if (moments.length) {
  const page = await open();
  for (const t of moments) writeFileSync(join(build, `still-${t}.jpg`), await shot(page, t, 80));
} else {
  const total = Math.round(timeline.duration * FPS), part = Math.ceil(total / WORKERS), dir = join(build, 'parts');
  mkdirSync(dir, { recursive: true });
  await Promise.all(Array.from({ length: WORKERS }, async (_, w) => {
    const page = await open();
    const enc = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-framerate', String(FPS), '-c:v', 'mjpeg', '-i', '-',
      '-c:v', 'libx264', '-qp', '0', '-preset', 'ultrafast', join(dir, `${w}.mkv`)], { stdio: ['pipe', 'inherit', 'inherit'] });
    for (let f = w * part; f < Math.min((w + 1) * part, total); f++)
      if (!enc.stdin.write(await shot(page, f / FPS))) await new Promise((r) => enc.stdin.once('drain', r));
    enc.stdin.end();
    await new Promise((r) => enc.on('close', r));
  }));
  writeFileSync(join(dir, 'list.txt'), Array.from({ length: WORKERS }, (_, w) => `file '${w}.mkv'`).join('\n'));
  ff(['-f', 'concat', '-safe', '0', '-i', join(dir, 'list.txt'), '-i', join(build, 'narration.wav'),
    '-vf', 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p', '-c:v', 'libx264', '-profile:v', 'high', '-crf', '21', '-preset', 'slow',
    '-g', '60', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-af', 'loudnorm=I=-17:TP=-3:LRA=7,aresample=192000,alimiter=limit=0.7:level=0', '-ar', '48000',
    '-c:a', 'aac', '-b:a', '128k', '-t', String(timeline.duration), '-movflags', '+faststart', join(build, 'how-to.mp4')]);
  writeFileSync(join(build, 'how-to-poster.jpg'), await shot(await open(), 2, 88));
  rmSync(dir, { recursive: true });
}
await browser.close();
