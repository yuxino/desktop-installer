// CI reads only JSON in the app checkout. It never runs a consumer build.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { languageNames, productIds, version } from '../src/compiler.mjs';

const [name, directory] = process.argv.slice(2);
const id = name?.toLowerCase();
if (!productIds.includes(id) || !directory) throw new Error('Expected a registered product and checkout path');
const read = path => JSON.parse(readFileSync(join(directory, 'src-tauri', path), 'utf8'));
const lock = read('installer-theme/theme.lock.json');
const nsis = read('tauri.windows.conf.json').bundle.windows.nsis;
if (lock.product !== id || lock.source !== 'yuxino/desktop-installer' || !/^\d+\.\d+\.\d+$/.test(lock.version)) {
  throw new Error('Unexpected installer lock');
}
const matches = lock.version === version && JSON.stringify(nsis.languages) === JSON.stringify(languageNames)
  && languageNames.every(key => nsis.customLanguageFiles?.[key] === `installer-theme/generated/${key}.nsh`);
if (!matches) {
  console.log(`::warning title=Installer version::${id} pins ${lock.version}. Compare with ${version} before the next app release.`);
} else {
  console.log(`${id} matches ${version} with ${languageNames.length} languages`);
}
