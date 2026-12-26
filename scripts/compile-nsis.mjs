import { spawnSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync, readdirSync, rmSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { root, productIds, languages } from '../src/compiler.mjs';

export function stageTauriLanguageFiles(directory) {
  const output = join(directory, '.tauri-languages');
  mkdirSync(output, { recursive: true });
  // Tauri's NSIS bundler unconditionally prepends a UTF-8 BOM to custom
  // language bytes. Do not strip one here: that would hide a broken bundle.
  for (const [name] of Object.values(languages)) {
    const content = readFileSync(join(directory, `${name}.nsh`));
    writeFileSync(join(output, `${name}.nsh`), Buffer.concat([Buffer.from([0xef, 0xbb, 0xbf]), content]));
  }
  return output;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const compiler = process.env.NSIS_COMPILER || 'makensis';
  const prefix = process.platform === 'win32' ? '/' : '-';
  const missingIcon = spawnSync(compiler, [`${prefix}V2`,
    `${prefix}DPREVIEW_OUTPUT=${join(root, 'dist', '.missing-icon-preview.exe')}`, 'preview.nsi'], {
    cwd: join(root, 'dist', productIds[0]), encoding: 'utf8', maxBuffer: 4 * 1024 * 1024,
  });
  if (missingIcon.status === 0 || !`${missingIcon.stderr}\n${missingIcon.stdout}`.includes('PREVIEW_ICON is required')) {
    console.error(missingIcon.error || 'Preview must reject a missing application icon instead of using the NSIS default');
    process.exit(1);
  }
  console.log('NSIS rejects previews without an explicit application icon');
  for (const id of productIds) {
    const directory = join(root, 'dist', id);
    const languageDirectory = stageTauriLanguageFiles(directory);
    // One multilingual test executable per product. Clear only legacy outputs
    // from this script so an incremental build cannot ship obsolete previews.
    for (const locale of Object.keys(languages)) {
      rmSync(join(directory, `preview-${locale}.exe`), { force: true });
    }
    const output = join(directory, 'preview.exe');
    const result = spawnSync(compiler, [`${prefix}V2`, `${prefix}WX`, `${prefix}DPREVIEW_METRICS`,
      `${prefix}DPREVIEW_ICON=${join(directory, 'preview.ico')}`,
      `${prefix}DPREVIEW_LANGUAGE_DIR=${languageDirectory}`, `${prefix}DPREVIEW_OUTPUT=${output}`, 'preview.nsi'], {
      cwd: directory, encoding: 'utf8', maxBuffer: 4 * 1024 * 1024,
    });
    if (result.status !== 0) { console.error(result.error || result.stderr + result.stdout); process.exit(1); }
    const outputs = readdirSync(directory).filter(name=>/^preview(?:-.*)?\.exe$/i.test(name));
    if (outputs.length !== 1 || outputs[0] !== 'preview.exe') throw new Error('Expected one multilingual preview');
    console.log(`${id}: one NSIS preview, ${Object.keys(languages).length} languages with Tauri encoding`);
  }
}
