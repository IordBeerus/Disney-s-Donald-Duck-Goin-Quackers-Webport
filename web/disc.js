// SPDX-License-Identifier: GPL-2.0-or-later
// Your copy of the game, kept in this browser's own storage (OPFS) after you choose it once.
// Accepts a disc image or a .zip containing one; zips are unpacked straight into storage.
const DIR = 'gq-disc-v1';
const DISC_RE = /\.(iso|gcm|rvz|gcz|ciso|wia|dol|elf)$/i;
const EXT = (name) => (name.match(/\.[^.]+$/) || ['.iso'])[0].toLowerCase();

async function storeDir(create) {
  try { return await (await navigator.storage.getDirectory()).getDirectoryHandle(DIR, { create }); }
  catch { return null; }
}

// The stored disc from an earlier visit, or null.
export async function loadStored() {
  const dir = await storeDir(false);
  if (!dir) return null;
  try {
    const info = JSON.parse(await (await (await dir.getFileHandle('disc.json')).getFile()).text());
    const file = await (await dir.getFileHandle(info.name)).getFile();
    return file.size === info.size ? { file, name: info.name } : null;
  } catch { return null; }
}

export async function forgetStored() {
  try { await (await navigator.storage.getDirectory()).removeEntry(DIR, { recursive: true }); } catch { /* nothing stored */ }
}

const counter = (total, onProgress) => {
  let n = 0;
  return new TransformStream({ transform(chunk, ctl) { n += chunk.byteLength; onProgress?.(total > 0 ? Math.min(1, n / total) : 0, n, total); ctl.enqueue(chunk); } });
};

// Find the disc inside a zip: returns { name, stream, total } (stream gives the unpacked bytes).
async function openZip(file) {
  const tailLen = Math.min(file.size, 65557);
  const tail = new DataView(await file.slice(file.size - tailLen).arrayBuffer());
  let eocd = -1;
  for (let i = tailLen - 22; i >= 0; i--) if (tail.getUint32(i, true) === 0x06054b50) { eocd = i; break; }
  if (eocd < 0) throw new Error("That file isn't a zip the page can read. Choose the disc image instead.");
  let count = tail.getUint16(eocd + 10, true), cdSize = tail.getUint32(eocd + 12, true), cdOff = tail.getUint32(eocd + 16, true);
  if (cdOff === 0xffffffff || count === 0xffff || cdSize === 0xffffffff) {   // zip64
    const loc = eocd - 20;
    if (loc < 0 || tail.getUint32(loc, true) !== 0x07064b50) throw new Error('Unsupported zip file.');
    const at = Number(tail.getBigUint64(loc + 8, true));
    const z = new DataView(await file.slice(at, at + 56).arrayBuffer());
    count = Number(z.getBigUint64(32, true)); cdSize = Number(z.getBigUint64(40, true)); cdOff = Number(z.getBigUint64(48, true));
  }
  const cd = new DataView(await file.slice(cdOff, cdOff + cdSize).arrayBuffer());
  let p = 0, best = null;
  for (let k = 0; k < count && p + 46 <= cd.byteLength && cd.getUint32(p, true) === 0x02014b50; k++) {
    const method = cd.getUint16(p + 10, true);
    let csize = cd.getUint32(p + 20, true), usize = cd.getUint32(p + 24, true), lho = cd.getUint32(p + 42, true);
    const nlen = cd.getUint16(p + 28, true), xlen = cd.getUint16(p + 30, true), clen = cd.getUint16(p + 32, true);
    const name = new TextDecoder().decode(new Uint8Array(cd.buffer, p + 46, nlen));
    for (let x = p + 46 + nlen, end = x + xlen; x + 4 <= end;) {
      const id = cd.getUint16(x, true), sz = cd.getUint16(x + 2, true);
      if (id === 1) {
        let q = x + 4;
        if (usize === 0xffffffff) { usize = Number(cd.getBigUint64(q, true)); q += 8; }
        if (csize === 0xffffffff) { csize = Number(cd.getBigUint64(q, true)); q += 8; }
        if (lho === 0xffffffff) lho = Number(cd.getBigUint64(q, true));
      }
      x += 4 + sz;
    }
    if (DISC_RE.test(name) && (!best || usize > best.usize)) best = { name, method, csize, usize, lho };
    p += 46 + nlen + xlen + clen;
  }
  if (!best) throw new Error("There's no GameCube disc image inside that zip.");
  const lh = new DataView(await file.slice(best.lho, best.lho + 30).arrayBuffer());
  const start = best.lho + 30 + lh.getUint16(26, true) + lh.getUint16(28, true);
  const raw = file.slice(start, start + best.csize);
  if (best.method === 0) return { name: best.name, stream: () => raw.stream(), total: best.csize };
  if (best.method !== 8 || typeof DecompressionStream !== 'function')
    throw new Error("This browser can't unpack that zip. Unzip it first and choose the disc file inside.");
  return { name: best.name, stream: () => raw.stream().pipeThrough(new DecompressionStream('deflate-raw')), total: best.usize };
}

// Keep a disc image in this browser's storage as `name`. Returns { file, name }.
// Used for a file the visitor chose (importDisc) and for the parts the site keeps (parts.js).
export async function storeDisc({ name, stream, total, onProgress }) {
  const counted = stream.pipeThrough(counter(total || 0, onProgress));

  try { await navigator.storage.persist?.(); } catch { /* the browser decides */ }
  const dir = await storeDir(true);
  let fh = null, w = null;
  if (dir) {
    try {
      for await (const key of dir.keys()) await dir.removeEntry(key).catch(() => {});
      fh = await dir.getFileHandle(name, { create: true });
      w = await fh.createWritable?.();
    } catch { w = null; }
  }
  if (!w) return { file: await new Response(counted).blob(), name };   // no storage here: play this visit only
  try {
    await counted.pipeTo(w);
  } catch (e) {
    await forgetStored();
    if (e?.name === 'QuotaExceededError') throw new Error('Not enough free disk space for the browser to keep the game (it needs about 1 GB).');
    throw e;
  }
  const stored = await fh.getFile();
  const info = await (await dir.getFileHandle('disc.json', { create: true })).createWritable();
  await info.write(JSON.stringify({ name, size: stored.size })); await info.close();
  return { file: stored, name };
}

// Take the file the visitor chose and keep the disc in this browser. Returns { file, name }.
export async function importDisc(file, onProgress) {
  let src;
  if (/\.zip$/i.test(file.name)) src = await openZip(file);
  else if (DISC_RE.test(file.name)) src = { name: file.name, stream: () => file.stream(), total: file.size };
  else throw new Error('Choose the game zip or a disc image (.iso, .rvz, .gcm…).');
  return storeDisc({ name: 'goin-quackers' + EXT(src.name), stream: src.stream(), total: src.total, onProgress });
}
