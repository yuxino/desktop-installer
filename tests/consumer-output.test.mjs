import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'node:fs';
import mutableFs from 'node:fs';
import { syncBuiltinESMExports } from 'node:module';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { Worker } from 'node:worker_threads';
import { buildTheme, fileNames } from '../src/consumer.mjs';
import { makeBundle } from './output-fixture.mjs';

function setup(t) {
  const dir = fs.mkdtempSync(join(tmpdir(), 'theme-output-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  makeBundle(dir);
  const out = join(dir, 'generated');
  const build = (check = false) => buildTheme(out, check, dir);
  build();
  return { dir, out, build, file: join(out, 'theme.nsh') };
}

test('warm output stays untouched and same-length corruption is repaired selectively', t => {
  const { dir, out, build } = setup(t);
  const paths = fileNames.map(name => join(out, name));
  for (const path of paths) fs.utimesSync(path, 100, 100);
  const changed = () => paths.filter(path => fs.statSync(path).mtimeMs !== 100000);
  build();
  assert.deepEqual(changed(), []);
  const bmp = join(out, 'sidebar.bmp');
  const data = fs.readFileSync(bmp);
  data[500] ^= 1;
  fs.writeFileSync(bmp, data);
  fs.utimesSync(bmp, 100, 100);
  assert.throws(() => build(true), /Stale/);
  assert.deepEqual(changed(), []);
  build();
  assert.deepEqual(changed(), [bmp]);
  build(true);
  fs.unlinkSync(bmp);
  build();
  build(true);
  fs.writeFileSync(join(dir, 'theme.bundle.br'), 'broken');
  assert.throws(() => build(), /corrupt/);
});

test('matching links are replaced without changing their target', t => {
  const { dir, file, build } = setup(t);
  const target = join(dir, 'target');
  fs.renameSync(file, target);
  fs.linkSync(target, file);
  build();
  assert.equal(fs.statSync(target).nlink, 1);
  fs.unlinkSync(file);
  try { fs.symlinkSync(target, file); } catch (err) {
    if (process.platform === 'win32' && err.code === 'EPERM') return t.skip('Symlink privilege unavailable');
    throw err;
  }
  build();
  assert.ok(fs.lstatSync(file).isFile());
  assert.deepEqual(fs.readFileSync(file), fs.readFileSync(target));
});

test('restore normal permissions and respect read-only output directories', {
  skip: process.platform === 'win32' || process.getuid?.() === 0,
}, t => {
  const { out, file, build } = setup(t);
  const expected = fs.statSync(file).mode;
  for (const mode of [0o444, 0o755, 0o000]) {
    fs.chmodSync(file, mode);
    build();
    assert.equal(fs.statSync(file).mode, expected);
  }
  fs.chmodSync(out, 0o555);
  try {
    build(true);
    assert.throws(() => build(), { code: 'EACCES' });
  } finally { fs.chmodSync(out, 0o755); }
});

test('failed replacement leaves no staging files', t => {
  const { out, file, build } = setup(t);
  fs.unlinkSync(file);
  fs.mkdirSync(file);
  assert.throws(() => build());
  assert.deepEqual(fs.readdirSync(out).sort(), fileNames);
});

test('a denied rename succeeds only if another worker installed the same file', t => {
  const { file, out, build } = setup(t);
  const expected = fs.readFileSync(file);
  const original = mutableFs.renameSync;
  let identical = true;
  try {
    mutableFs.renameSync = (from, to) => {
      if (to !== file) return original(from, to);
      // Windows may deny a rename while another worker has the destination open.
      fs.writeFileSync(to, identical ? expected : Buffer.alloc(expected.length));
      throw Object.assign(new Error('destination busy'), { code: 'EPERM' });
    };
    syncBuiltinESMExports();
    fs.unlinkSync(file);
    build();
    build(true);
    identical = false;
    fs.unlinkSync(file);
    assert.throws(() => build(), { code: 'EPERM' });
    assert.deepEqual(fs.readdirSync(out).sort(), fileNames);
  } finally {
    mutableFs.renameSync = original;
    syncBuiltinESMExports();
  }
});

test('same-process workers can materialize one bundle concurrently', async t => {
  const { dir, out, build } = setup(t);
  fs.rmSync(out, { recursive: true });
  const url = new URL('../src/consumer.mjs', import.meta.url);
  const results = await Promise.allSettled([1, 2].map(() => new Promise((resolve, reject) => {
    const worker = new Worker(`
      const { workerData: d } = require('node:worker_threads');
      import(d.url).then(m => m.buildTheme(d.out, false, d.dir));
    `, { eval: true, workerData: { url: url.href, dir, out } });
    worker.on('error', reject);
    worker.on('exit', code => code ? reject(new Error('worker exit ' + code)) : resolve());
  })));
  for (const result of results) if (result.status === 'rejected') throw result.reason;
  build(true);
  assert.deepEqual(fs.readdirSync(out).sort(), fileNames);
});
