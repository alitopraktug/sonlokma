// Demo paket fotoğraflarını üretir: node tools/demo-images.mjs [--dry-run] [--only=bakery-simit]
import { access, mkdir, writeFile } from 'node:fs/promises';
import { businesses, photoFile } from '../backend/src/demo/demo-catalog.js';

const model = process.env.GEMINI_IMAGE_MODEL || 'gemini-nano-banana-3';
const folder = new URL('../landing/demo/', import.meta.url);
const dryRun = process.argv.includes('--dry-run');
const only = process.argv.find(arg => arg.startsWith('--only='))?.slice(7);
const key = process.env.GEMINI_API_KEY;

const places = {
  BAKERY: 'on the wooden counter of a small neighborhood bakery in Istanbul',
  CAFE: 'on a table in a small Istanbul coffee shop',
  MARKET: 'on the counter of a neighborhood greengrocer in Istanbul',
  RESTAURANT: 'on the counter of a home-style Turkish eatery'
};

const prompt = (shop, pack) =>
  `Realistic phone photo of a surplus food package: ${pack.scene}, in or next to a plain brown kraft paper bag, ` +
  `${places[shop.category]}. Warm early evening light, natural imperfect arrangement, true-to-life portion size, ` +
  'shallow depth of field, food fills the frame. No people, no text, no logo, no brand, no price tag, no watermark.';

async function generate(text) {
  const response = await fetch('https://generativelanguage.googleapis.com/v1beta/interactions', {
    method: 'POST', signal: AbortSignal.timeout(90_000),
    headers: { 'x-goog-api-key': key, 'Content-Type': 'application/json', 'Api-Revision': '2026-05-20' },
    body: JSON.stringify({ model, input: [{ type: 'text', text }],
      response_format: { type: 'image', mime_type: 'image/jpeg', aspect_ratio: '4:3' } })
  });
  if (!response.ok) throw new Error('Gemini ' + response.status);
  const { steps = [] } = await response.json();
  const image = steps.filter(step => step.type === 'model_output')
    .flatMap(step => step.content ?? []).find(part => part.type === 'image');
  if (!image?.data) throw new Error('Yanıtta görsel yok');
  return Buffer.from(image.data, 'base64');
}

const jobs = businesses.flatMap(shop => shop.packages.map(pack => ({ file: photoFile(shop, pack), text: prompt(shop, pack) })))
  .filter(job => !only || job.file === only + '.jpg');
if (!jobs.length) throw new Error('Bu adla paket yok: ' + only);
if (!dryRun && !key) throw new Error('GEMINI_API_KEY tanımlı değil');
await mkdir(folder, { recursive: true });

for (const { file, text } of jobs) {
  if (dryRun) { console.log(file + '\n' + text + '\n'); continue; }
  const target = new URL(file, folder);
  if (await access(target).then(() => true, () => false)) { console.log('var, atlandı: ' + file); continue; }
  try {
    await writeFile(target, await generate(text));
    console.log('hazır: ' + file);
  } catch (error) {
    console.error('olmadı: ' + file + ' (' + error.message + ')');
    process.exitCode = 1;
  }
}
