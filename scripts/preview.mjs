import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { crc32, deflateSync } from 'node:zlib';
import { root, productIds, readPreviewIcon, compileProduct, languages, layout, version } from '../src/compiler.mjs';
import { presentation } from '../src/presentation.mjs';

const destination = resolve(process.argv[2] || join(root, 'dist/preview.html'));
const defaultLocale = process.argv[3] || 'en';
if (!Object.hasOwn(languages,defaultLocale)) throw new Error('Unknown preview locale');
const messages = JSON.parse(readFileSync(join(root, 'locales/messages.json')));
const ui = JSON.parse(readFileSync(join(root, 'locales/preview.json')));

// The validated 24-bit native BMP is bottom-up BGR. Embed those same pixels as
// an RGB PNG to avoid a 13 MB HTML file. No package or remote asset required.
function png(bitmap) {
  const int = value => { const b=Buffer.alloc(4); b.writeUInt32BE(value); return b; };
  function chunk(name, bytes) {
    const data=Buffer.concat([Buffer.from(name),bytes]);
    return Buffer.concat([int(bytes.length),data,int(crc32(data))]);
  }
  const w=bitmap.readUInt32LE(18), h=bitmap.readUInt32LE(22);
  const rows=Buffer.alloc((1+w*3)*h);
  for(let y=0;y<h;y++) {
    const row=y*(1+w*3);
    rows[row]=1; // Sub filter
    for(let x=0;x<w*3;x++) {
      const from=54+(h-y-1)*w*3+x+2-2*(x%3);
      rows[row+1+x]=bitmap[from]-(x<3?0:bitmap[from-3]);
    }
  }
  return Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),
    chunk('IHDR',Buffer.concat([int(w),int(h),Buffer.from([8,2,0,0,0])])),
    chunk('IDAT',deflateSync(rows)),chunk('IEND',Buffer.alloc(0))]).toString('base64');
}
const products = productIds.map(id => {
  const {product,files}=compileProduct(id);
  return { ...product, ...presentation(id),
    icon: 'data:image/x-icon;base64,'+readPreviewIcon(id).toString('base64'),
    image: 'data:image/png;base64,'+png(files['sidebar.bmp']) };
});
for (const [locale, [language]] of Object.entries(languages)) {
  ui[locale].shortcut = readFileSync(join(root, 'locales', `${language}.nsh`), 'utf8').match(/^LangString createDesktop \S+ "([^"]+)"/m)[1];
}
const data = JSON.stringify({ products, messages, languages, ui, layout, defaultLocale, version }).replaceAll('<', '\\u003c');
const html = readFileSync(join(root, 'src/preview.html'), 'utf8').replace('__INSTALLER_DATA__', () => data);
mkdirSync(dirname(destination), {recursive:true});
writeFileSync(destination, html);
console.log(destination);
