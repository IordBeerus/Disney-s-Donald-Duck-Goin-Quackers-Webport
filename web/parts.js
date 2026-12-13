// SPDX-License-Identifier: GPL-2.0-or-later
// A disc image can be kept next to the site as numbered parts, because GitHub refuses single files
// over 100 MB. disc/manifest.json lists the parts; the browser downloads them in order, joins them
// into its own storage (see disc.js) and hands the file to the emulator, which reads it from disk.
import { loadStored, storeDisc } from './disc.js';

const DIR = 'disc/';

// Where the parts are: disc/ next to the page by default, or ?disc=<folder url> for another host.
function partsDir() {
  let at = null;
  try { at = new URLSearchParams(location.search).get('disc'); } catch { /* no query string */ }
  if (!at) return new URL(DIR, location.href);
  return new URL(at.endsWith('/') ? at : at + '/', location.href);
}

// One stream made of every part, fetched one after another so the browser never holds them all.
function joined(parts, dir) {
  const it = (async function* () {
    for (const part of parts) {
      const name = typeof part === 'string' ? part : part.name;
      const url = new URL(name, dir);
      const r = await fetch(url, { cache: 'no-store' });
      if (!r.ok) throw new Error(`Could not download ${name} (${r.status}).`);
      if (!r.body) { const all = new Uint8Array(await r.arrayBuffer()); if (all.length) yield all; continue; }
      for await (const chunk of r.body) yield chunk;
    }
  })();
  return new ReadableStream({
    async pull(controller) {
      try {
        const { value, done } = await it.next();
        if (done) controller.close(); else controller.enqueue(value);
      } catch (e) { controller.error(e); }
    },
    cancel() { try { it.return?.(); } catch { /* already stopped */ } },
  });
}

// The manifest of parts this site keeps, or null when it keeps none.
export async function readParts() {
  const dir = partsDir();
  let m;
  try {
    const r = await fetch(new URL('manifest.json', dir), { cache: 'no-store' });
    if (!r.ok) return null;
    m = await r.json();
  } catch { return null; }
  if (!m?.file || !Array.isArray(m.parts) || m.parts.length === 0) return null;
  return { dir, file: String(m.file), size: Number(m.size) || 0, parts: m.parts };
}

// The disc from the parts, kept in this browser for the visits after this one.
// Returns { file, name } like importDisc, or null when the site keeps no parts.
export async function loadFromParts(onProgress) {
  const m = await readParts();
  if (!m) return null;
  const stored = await loadStored();
  if (stored && stored.name === m.file && (!m.size || stored.file.size === m.size)) return stored;
  const total = m.size || m.parts.reduce((n, p) => n + (Number(p?.size) || 0), 0);
  return storeDisc({ name: m.file, stream: joined(m.parts, m.dir), total, onProgress });
}
