const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const bundle = require('../WEB/game-bundle.cjs');
const {unzipSync} = require('../WEB/node_modules/fflate');
const {Headless,wait} = require('../TOOLS/scenarios/headless.cjs');
const {controls} = require('../TOOLS/scenarios/lapland.cjs');

async function check(dir,save) {
  const classic = fs.readFileSync('WEB/assets/classic.jsdos');
  const files = unzipSync(bundle(dir,classic).archive);
  const exe = path.join(dir,'KB2.EXE');
  assert.deepEqual(Buffer.from(files['KB2.EXE']),fs.readFileSync(exe));
  assert.deepEqual(Object.keys(files).filter(n=>/(^|\/)LAP/i.test(n)),[]);
  // Load the campaign saved in Lapland after victory with the plain executable.
  const r = await Headless.start(files,{base:save,exe});
  const {key,turn} = controls(r);
  await key('enter');
  await wait(()=>r.byte('Runtime.IdleCounter') && r.byte('Campaign.Island')===1,'return home');
  assert.deepEqual(r.summary().hero,[3,3]);
  assert.equal(r.byte('Runtime.HeroOnShip'),1);
  await key('v');
  const pixel = (x,y)=>Buffer.from(r.rgb.buffer,r.rgb.byteOffset,r.rgb.length).readUIntBE((y*640+x)*3,3);
  await wait(()=>r.field('Runtime.PictureFileName').includes('STATUS.PIC') &&
    pixel(364,177)===0xffffff && pixel(364,205)===0x00aa00,'permanent award');
  await turn('esc');
  await turn('n',7,'esc');
  assert.equal(r.byte('Campaign.Island'),1);
  await turn('s','enter');
  const bytes = Buffer.from(r.mod.FS.readFile('KB2.DAT'));
  assert.ok(bytes.includes('KB2T') && !bytes.includes('KB2X'));
  assert.deepEqual(r.errors,[]);
  console.log('PASS plain web archive, load winter save, award, disabled route and save again');
}

check(process.argv[2],process.argv[3]).then(()=>process.exit(0),err=>{console.error(err);process.exit(1)});
