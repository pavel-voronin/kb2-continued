// Native input for the Lapland checkpoints and the full campaign test.
const assert = require('node:assert/strict');
const {wait, sleep} = require('./headless.cjs');
const {blackBattleCursor} = require('./frame.cjs');

const keys = {
  m:[50,109], i:[23,105], up:[72], down:[80], left:[75], right:[77], enter:[28,13], esc:[1,27],
  n:[49,110], y:[21,121], s:[31,115], u:[22,117], v:[47,118], e:[18,101], f:[33,102]
};

function controls(r) {
  const day = () => r.byte('Campaign.Days');
  const hero = () => r.summary().hero;
  async function key(k) {
    const [scan,ascii] = keys[k] || [+k+1,48+(+k)];
    r.key(scan,ascii);
    // Invalid menu choices can leave every pixel unchanged. The caller waits
    // for the game effect, such as a new day, a battle cursor or a new island.
    await wait(() => r.keyboardEmpty(),'input '+k);
  }
  async function turn(...seq) {
    const d = day();
    for (const k of seq) await key(k);
    await wait(() => day()!==d,'turn '+seq.join(' ')+' from '+hero());
  }
  // Use the same initiative for each assault. No change to the opponents, damage or result.
  async function fight(count) {
    await key('up');
    r.seed(1);
    await key('y');
    const cursor = y => blackBattleCursor(r.rgb,{x:0,y});
    for (let i=0;i<count;i++) {
      await wait(() => [0,1,2,3,4].some(cursor),'archer '+i+' at '+hero());
      const selected = [0,1,2,3,4].find(cursor);
      for (let n=0;n<Math.abs(selected-i);n++) await key(i>selected?'down':'up');
      const target = 4-i;
      assert.equal(r.field('Runtime.BattleField')[25+target],32+i*3);
      await key('s');
      for (let x=0;x<5;x++) await key('right');
      for (let step=0;step<Math.abs(target-i);step++) await key(i<target?'down':'up');
      await key('enter');
      await wait(() => !r.field('Runtime.BattleField')[25+target],'defeat guard '+i);
    }
    // The dragon resists the first six blows. Let it attack and take counterattacks.
    if (count===5) {
      for (let round=0;round<9 && !r.byte('Runtime.BattleResult');round++) {
        await wait(() => r.byte('Runtime.BattleResult') || [0,1,2,3,4].some(cursor),'dragon round');
        if (r.byte('Runtime.BattleResult')) break;
        await key('e');
        await sleep(250);
      }
    }
    await wait(() => r.byte('Runtime.BattleResult')===1,'win battle');
  }

  return {key, turn, fight};
}

const stages = ['town','guard','castle','victory','departure','snow','joy','dwelling','chest'];

function victoryReady(r) {
  if (!r.field('Runtime.PictureFileName').includes('LAPWIN.PIC')) return false;
  const frame = Buffer.from(r.rgb.buffer,r.rgb.byteOffset,r.rgb.length);
  return frame.readUIntBE((20*640+20)*3,3)===0x0000aa && frame.readUIntBE((65*640+319)*3,3)===0xffffff;
}

async function reach(r, stage) {
  if (stage!=='snow' && stage!=='joy') return reachPosition(r,stage);
  // A native snapshot also saves the OPL playhead. Let travel finish,
  // then capture the short rest before the first note of the next loop.
  const track=stage==='snow'?'LAPSNOW':'LAPJOY';
  const vgm=require('node:fs').readFileSync(require.resolve('../../SRC/MUSIC/'+track+'.VGM'));
  const period=vgm.readUInt32LE(0x20);
  const disk=r.mod.FS, open=disk.open;
  let start;
  disk.open=function(...args) {
    const stream=open.apply(this,args);
    if (stream.node.name===track+'.MUS') start=r.audioSamples;
    return stream;
  };
  try {
    const kind=await reachPosition(r,stage);
    assert.ok(start!==undefined,track+' must be playing');
    // Include the two frame settling delays in assemble.cjs.
    const until=start+period-Math.round(0.35*44100);
    await wait(()=>r.audioSamples>=until,track+' loop',60000);
    return kind;
  } finally {
    disk.open=open;
  }
}

async function reachPosition(r, stage) {
  assert.ok(stages.includes(stage),'Unknown Lapland checkpoint');
  const {key, turn, fight} = controls(r);
  const [x,y] = r.summary().hero;
  assert.equal(r.map(x-1,y),22,'Start east of the snow stone');
  assert.equal(r.map(x,y+1),14,'Start north of the ship');
  await turn('left','enter');
  await turn('down');
  await turn('n',7,'enter','enter');
  await wait(() => r.map(17,31)===7 && r.byte('Campaign.Days')===200,'arrival at Lapland');
  await turn('up');
  assert.deepEqual(r.summary().hero,[18,31]);
  if (stage==='snow') return 'world';
  if (stage==='town') {
    await key('left');
    await wait(() => r.byte('Runtime.TownPictureLoaded'),'town artwork');
    return 'dialog';
  }
  await turn('left','esc');
  await turn('up','enter');
  if (stage==='dwelling' || stage==='chest') {
    for (const k of ['left','left','left','up','left','left','left']) await turn(k);
    if (stage==='chest') {
      assert.deepEqual(r.summary().hero,[12,29]);
      assert.equal(r.map(12,28),10,'Chest to the north');
      return 'world';
    }
    for (const k of ['down','down','left','left']) await turn(k);
    assert.deepEqual(r.summary().hero,[10,31]);
    assert.equal(r.map(10,30),8,'Dwelling to the north');
    return 'world';
  }
  for (const [row,steps] of [[27,3],[20,7]]) {
    for (let i=0;i<steps;i++) await turn('up');
    assert.deepEqual(r.summary().hero,[18,row]);
    assert.equal(r.map(18,row-1),5,'Guard on approach');
    if (row===20 && stage==='guard') return 'world';
    await fight(3);
    await turn('enter');
  }
  await turn('up');
  assert.deepEqual(r.summary().hero,[18,19]);
  assert.equal(r.map(18,18),2,'Hostile castle');
  if (stage==='castle') return 'world';
  await fight(5);
  await wait(() => r.map(18,18)===18,'Liberated castle');
  await key('enter');
  await wait(() => victoryReady(r),'Victory picture');
  if (stage==='victory') return 'dialog';
  await turn('esc');
  await turn('u',4,'down','enter');
  assert.deepEqual(r.summary().hero,[16,30]);
  for (const k of ['right','right','down']) await turn(k);
  assert.deepEqual(r.summary().hero,[18,31]);
  if (stage==='joy') return 'world';
  await turn('down');
  assert.equal(r.byte('Runtime.HeroOnShip'),1);
  await key('n');
  return 'dialog';
}

module.exports = {controls, stages, reach, victoryReady};
