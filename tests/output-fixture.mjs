import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { brotliCompressSync, constants } from 'node:zlib';
import { digest, fileNames } from '../src/consumer.mjs';

export function makeBundle(dir) {
  const bmp = Buffer.alloc(54 + 656 * 1256 * 3);
  bmp.write('BM');
  for (const [offset, value] of [[2, bmp.length], [10, 54], [14, 40], [18, 656], [22, 1256]]) {
    bmp.writeUInt32LE(value, offset);
  }
  bmp.writeUInt16LE(1, 26);
  bmp.writeUInt16LE(24, 28);
  const files = {};
  for (const name of fileNames) {
    const data = name === 'sidebar.bmp' ? bmp : Buffer.from(name.repeat(256));
    files[name] = { size: data.length, sha256: digest(data), data: data.toString('base64') };
  }
  const meta = { product: 'fixture', version: '1.0.0' };
  const raw = Buffer.from(JSON.stringify({ format: 'yuxino-installer-v2', ...meta, files }));
  const bytes = brotliCompressSync(raw, { params: { [constants.BROTLI_PARAM_QUALITY]: 1 } });
  writeFileSync(join(dir, 'theme.bundle.br'), bytes);
  writeFileSync(join(dir, 'theme.lock.json'), JSON.stringify({
    format: 'yuxino-installer-lock-v2', ...meta, size: bytes.length, unpackedSize: raw.length, sha256: digest(bytes),
  }));
}
