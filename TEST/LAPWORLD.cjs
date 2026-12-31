const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {execFileSync} = require('node:child_process');

// Read the four maps built by Turbo Pascal. Use the same DOSBox as the game tests.
function buildMaps() {
  const root = path.resolve(__dirname, '..');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'kb2-isle-'));
  const file = name => path.join(dir, name);
  try {
    for (const folder of ['SRC', 'SRC/LAPLAND']) {
      const source = path.join(root, folder);
      for (const name of fs.readdirSync(source)) {
        if (/\.pas$/i.test(name)) fs.copyFileSync(path.join(source, name), file(name));
      }
    }
    const resources = path.join(root, 'WEB/.build/dev/build/SRC/DIST');
    for (const name of fs.readdirSync(resources)) {
      if (/\.(pic|fnt)$/i.test(name)) fs.copyFileSync(path.join(resources, name), file(name));
    }
    for (const name of ['TPC.EXE', 'TURBO.TPL']) fs.copyFileSync(path.join(root, 'PASCAL', name), file(name));
    fs.copyFileSync(path.join(__dirname, 'SCENARIOS/LAPISLE.PAS'), file('LAPISLE.PAS'));
    execFileSync('pwsh', ['-NoProfile', '-File', path.join(__dirname, 'HOST/dos.ps1'), '-Work', dir,
      '-Commands', 'TPC LAPISLE.PAS /B /DLAPLAND > BUILD.LOG\nLAPISLE', '-TimeoutSeconds', '120']);
    if (fs.existsSync(file('ISLE.ERR'))) throw Error(fs.readFileSync(file('ISLE.ERR'), 'ascii'));
    if (!fs.existsSync(file('ISLE.BIN'))) throw Error(fs.readFileSync(file('BUILD.LOG'), 'ascii'));
    return fs.readFileSync(file('ISLE.BIN'));
  } finally {
    fs.rmSync(dir, {recursive: true, force: true});
  }
}

const size = 66 * 66;
const maps = buildMaps();
assert.equal(maps.length, 4 * size + 1, 'The DOS checks must reach the end');
const terrain = maps.subarray(0, size);
for (let i = 1; i < 4; i++) assert.deepEqual(maps.subarray(size * i, size * (i + 1)), terrain);
const at = (x, y) => terrain[66 * x + y];
const walk = [0, 5, 9, 10];
const count = id => terrain.filter(tile => tile === id).length;
for (const [tile, n] of [[1,1], [2,1], [3,1], [5,6], [7,1], [8,5], [9,3], [10,6]]) assert.equal(count(tile), n);

// Mark all positions the hero can reach on foot. The hero stays outside buildings.
const queue = [[18, 31]];
const reached = new Set([66 * 18 + 31]);
for (const [x, y] of queue) {
  for (let i = x - 1; i <= x + 1; i++) for (let j = y - 1; j <= y + 1; j++) {
    const key = 66 * i + j;
    if (reached.has(key)) continue;
    reached.add(key);
    if (walk.includes(at(i, j)) || (at(i, j) >= 32 && at(i, j) < 48)) queue.push([i, j]);
  }
}
for (let x = 0; x <= 65; x++) for (let y = 0; y <= 65; y++) {
  const tile = at(x, y);
  if (x < 2 || x > 34 || y < 2 || y > 34) assert.equal(tile, 63);
  else if (tile >= 32) {
    const same = (i, j) => (at(i, j) >> 4) === (tile >> 4);
    const edges = same(x,y-1) + 2*same(x,y+1) + 4*same(x-1,y) + 8*same(x+1,y);
    assert.equal(tile & 15, edges, 'Terrain at ' + [x, y]);
  } else {
    assert.ok([0, 1, 2, 3, 5, 7, 8, 9, 10].includes(tile));
    assert.ok(reached.has(66 * x + y), 'Unreachable tile at ' + [x, y]);
  }
}

// The pass has two guards. The forest route meets only the castle guard.
let guards = 0;
for (let y = 31; y >= 19; y--) {
  assert.ok(walk.includes(at(18, y)));
  if (at(18, y) === 5) guards++;
}
assert.equal(guards, 2);
const trail = [[18,31],[17,30],[16,30],[15,29],[14,29],[13,29],[12,28],[11,28],[10,28],[9,27],[8,26],
  [8,25],[8,24],[9,23],[10,23],[11,22],[12,21],[13,20],[14,19],[15,18],[16,18],[17,19]];
for (const [x, y] of trail) {
  assert.ok(walk.includes(at(x,y)), 'Forest route at ' + [x,y]);
  for (let i = x - 2; i <= x + 2; i++) for (let j = y - 2; j <= y + 2; j++) {
    if (at(i, j) === 5 && !(i === 8 && j === 26)) assert.deepEqual([i, j], [18,19]);
  }
}
console.log('PASS Lapland terrain, guards, dwellings, routes and ship');
