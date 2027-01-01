const assert = require('node:assert/strict');
const fs = require('node:fs');
const {Headless, wait, sleep, sourceLayout} = require('../TOOLS/scenarios/headless.cjs');
const {game} = require('../TOOLS/scenarios/assemble.cjs');
const {controls, victoryReady} = require('../TOOLS/scenarios/lapland.cjs');
const S = require('../TOOLS/scenarios/semantic.cjs');

const layout = sourceLayout('WEB/.build/dev/build/SRC/DIST/KB2.EXE');

// Near the edge of a burst the sparks lose horizontal speed and turn down.
// Moving a straight radial pattern down as a whole cannot leave this trail.
function hasFallingTrail(rgb,cx,cy,radius) {
  for (const sign of [-1,1]) {
    for (let dx=Math.ceil(radius*0.75);dx<=radius;dx++) {
      let rows = 0;
      for (let y=cy+3;y<=70;y++) {
        const i = (640*y+cx+sign*dx)*3;
        const lit = rgb[i-3] || rgb[i-2] || rgb[i] || rgb[i+1] || rgb[i+3] || rgb[i+4];
        rows = lit ? rows+1 : 0;
        if (rows>=6) return true;
      }
    }
  }
  return false;
}

async function checkLights(r,card) {
  // The fourth burst has one spark on the snow line in the opening frame.
  const windows = [[48,19,96,52],[192,19,72,52],[384,19,72,52],[504,19,96,53],[288,42,64,42]];
  const balls = [[320,113],[298,128],[341,127],[279,161],[310,164],[344,160],[268,200],
    [302,198],[342,201],[373,198],[251,241],[289,238],[323,243],[360,239],[390,237],
    [234,277],[275,275],[329,278],[372,277],[404,276]];
  const areas = windows.concat(balls.map(([x,y])=>[x-5,y-3,11,7]));
  const changed = new Set(), returned = new Set();
  const steps = windows.slice(0,4).map(()=>[]);
  const bursts = [[96,43,43],[223,47,30],[416,42,34],[554,43,43]];
  const falling = new Set();
  const launches = new Set();
  const campaign = Buffer.from(r.field('Campaign')), seed = r.currentSeed();
  const end = Date.now()+6200;
  let sample = 0;
  while (Date.now()<end) {
    await sleep(45);
    sample++;
    const rgb = Buffer.from(r.rgb);
    for (const [index,[x,y,w,h]] of areas.entries()) {
      if (index<4 && steps[index].includes('dark') && hasFallingTrail(rgb,...bursts[index]))
        falling.add(index);
      let different = false, sparks = 0;
      for (let row=y;row<y+h;row++) {
        const start=(row*640+x)*3, stop=start+w*3;
        if (!card.subarray(start,stop).equals(rgb.subarray(start,stop))) different = true;
        if (index<4) for (let i=start;i<stop;i+=3) if (rgb[i] || rgb[i+1]) sparks++;
        card.copy(rgb,start,start,stop); // mask the animated areas before comparing the rest
      }
      if (different) changed.add(index);
      else if (changed.has(index)) returned.add(index);
      if (index<4) {
        const state = sparks<9?'dark':sparks<60?'trail':'burst';
        if (steps[index].at(-1)==='dark' && state==='trail') launches.add(sample);
        if (steps[index].at(-1)!==state) steps[index].push(state);
      }
    }
    assert.ok(card.equals(rgb),'Only sky, star and ornaments can move');
  }
  for (const phases of steps) assert.match(phases.join(' '),/dark trail burst .*dark/,'Rocket rises, bursts and fades');
  assert.ok(launches.size>=4,'Staggered rockets');
  assert.equal(falling.size,4,'All four repeating fireworks must leave falling trails');
  for (let i=4;i<areas.length;i++) assert.ok(returned.has(i),'Light '+i+' glints and returns to the original');
  assert.ok(campaign.equals(r.field('Campaign')));
  assert.equal(r.currentSeed(),seed);
}

// Inspect the actual DOS title, before the artwork buffers are reused by the world.
async function checkTitleSnow(r) {
  function bank(index,size) {
    const p = r.field('Runtime.PictureBanks').readUInt32LE(index*4);
    const base = ((p>>>16)*16+(p&65535)+15)&~15;
    return Buffer.from(r.mod.HEAPU8.buffer,r.ram+base,size);
  }
  const rows = Array.from({length:5},(_,i)=>bank(i,640*70));
  const field = bank(5,960+512*16);
  const frames = () => field.readUInt16LE(956);
  const steps = () => field.readUInt16LE(958);
  const snow = () => rows.reduce((sum,b)=>sum+b.reduce((n,v)=>n+(v>>7),0),0);
  const seed = r.currentSeed();
  const {key} = controls(r);
  await wait(()=>frames()>=3,'first snowfall');
  const first = Buffer.from(r.rgb), initial = snow(), firstStep = steps();
  const firstFrame = frames();
  await wait(()=>steps()>=firstStep+65,'two seconds of snowfall');
  assert.ok(frames()>firstFrame+1 && frames()-firstFrame<steps()-firstStep);
  assert.equal(seed,r.currentSeed(),'Snow must not consume campaign randomness');
  assert.ok(snow()>initial+10,'Settled snow accumulates');
  let moving = 0;
  for(let y=0;y<350;y++)for(let x=0;x<640;x++){
    const v = rows[Math.floor(y/70)][(y%70)*640+x];
    const pixel = (640*y+x)*3;
    const changed = r.rgb[pixel]!==first[pixel] || r.rgb[pixel+1]!==first[pixel+1] ||
      r.rgb[pixel+2]!==first[pixel+2];
    if(x<4 || x>634 || y<19 || y>345 || (x>=502 && y<=155)){
      if(changed || v&128)assert.fail('Snow on frame or menu at '+[x,y]);
    }else if(changed) moving++;
    if((v&128) && [4,5,7].includes(v&63))assert.fail('Permanent snow on a warm surface at '+[x,y]);
  }
  assert.ok(moving>200,'Moving flakes visible on the EGA page');
  const old = snow();
  await key('down');
  await key('enter');
  await sleep(120);
  const paused = steps();
  await sleep(220);
  assert.equal(steps(),paused,'Snow stops while selecting difficulty');
  await key('esc');
  await wait(()=>steps()<firstStep+30 && frames()>=2,'snow reset after difficulty menu');
  assert.ok(snow()<old,'No old drifts after returning to the menu');
  await key('up');
  // The caller selects Continue and follows the loaded campaign to Lapland.
}

async function play(file) {
  // WORLD is a generated pre-event save. Put a ship one step from its eastern stone.
  const base = S.decode(layout, fs.readFileSync(file));
  const plan = S.compile(layout, base, {
    version:1, id:'lapland', title:'Lapland', location:{island:1,position:{x:59,y:19}},
    hero:{leadership:1000000}, economy:{gold:900000,income:5000},
    calendar:{days:140,weeks:60}, progress:{unlockedIslands:1,
      contractIsland:1,contractSlot:1,contracts:{1:{1:{island:4,slot:1}}},
      // The port at (5,33) is the third town in this campaign.
      visitedTowns:{0:{island:1,slot:3}}, visitedCastles:{0:{island:1,slot:1}}},
    magic:{magicPower:6,scrolls:{2:6,3:6}},
    army:{siegeEngineOwned:true,active:[
      {species:5,count:9000},{species:10,count:2100},{species:18,count:1200},
      {species:20,count:250},{species:2,count:25000}],reserve:[]},
    world:{map:{1:{59:{19:'grass',20:'ship'}}}},
    ship:{shipOwned:true,ship:{x:59,y:20},shipIsland:1,shipBackground:48}
  });
  const resources = game();
  let r, key, turn, fight, tracks;
  // Observe DOS file opens so a town visit cannot silently restart the island loop.
  function music(...names) {
    assert.deepEqual(tracks.splice(0),names);
  }
  const field = name => new S.State(layout,r.field('Campaign')).get(name);
  const hero = () => r.summary().hero;
  const ship = () => r.byte('Runtime.HeroOnShip');
  const day = () => r.byte('Campaign.Days');
  const pixel = (x,y) => Buffer.from(r.rgb.buffer,r.rgb.byteOffset,r.rgb.length).readUIntBE((y*640+x)*3,3);
  async function panel(rows) {
    const top = 312-8*rows;
    await wait(() => pixel(4,top)===0xffffff && pixel(300,top)===0xffffff &&
      pixel(300,top+1)===0xaaaaaa,'panel of '+rows+' rows');
    await sleep(60);
    // Snow can be white at both sample points. Check the full width of the border.
    const above = (top-1)*640;
    assert.ok(r.rgb.subarray((above+4)*3,(above+635)*3).some(c => c!==255),'No old panel above the new one');
  }
  let townPicture;
  async function petition(lines) {
    // The town picture ends at y=231. Its menu and both messages share the frame below it.
    const body = () => r.rgb.subarray(19*640*3);
    const ink = y => {
      for (let i=y;i<y+8;i++) if (r.rgb.subarray((640*i+16)*3,(640*i+624)*3).some(Boolean)) return true;
      return false;
    };
    await wait(() => r.byte('Runtime.TownPictureLoaded') && ink(252) && ink(316),'town menu');
    await sleep(80);
    const menu = Buffer.from(body());
    assert.ok(r.field('Runtime.PictureFileName').includes('LAPTOWN.PIC'),'Winter town');
    assert.equal(pixel(30,200),0xffffff,'Snow in the courtyard');
    for (let y=137;y<=154;y++) {
      assert.equal(pixel(248,y),0,'The frozen fountain must leave the door joint visible');
      for (let x=230;x<=266;x++) assert.notEqual(pixel(x,y),0xffffff,'No water jets on the doors');
    }
    for (let y=162;y<=174;y++) {
      for (let x=230;x<=266;x++) assert.equal(pixel(x,y),pixel(222,y),'Unbroken steps behind the ice');
    }
    assert.equal(pixel(250,182),0x55ffff,'Ice in the basin');
    const picture = menu.subarray(0,(232-19)*640*3);
    if (townPicture) assert.ok(picture.equals(townPicture),'Same town after victory');
    else townPicture = picture;
    await key(1);
    await wait(() => !ink(252) && !ink(268),'town menu replaced');
    await sleep(80);
    assert.equal(pixel(300,232),0xffffff,'Town message must touch the bottom of the artwork');
    assert.equal(pixel(300,233),0xaaaaaa);
    assert.equal(pixel(300,345),0xffffff);
    for (let i=0;i<9;i++) assert.equal(ink(252+i*8),i>=3 && i<3+lines,'Town message line '+i);
    await key('enter');
    await wait(() => menu.equals(body()),'town artwork and menu restored');
  }
  const pos = (x,y) => assert.deepEqual(hero(),[x,y]);
  const start = async (baseBytes,checkTitle=false) => {
    r = await Headless.start(resources,{baseBytes});
    ({key,turn,fight} = controls(r));
    tracks = [];
    const disk = r.mod.FS, open = disk.open;
    disk.open = function(file,...args) {
      const stream = open.call(this,file,...args);
      if (/\.MUS$/i.test(stream.path)) tracks.push(stream.node.name.split('.')[0]);
      return stream;
    };
    if (checkTitle) await checkTitleSnow(r);
    r.seed(36);
    r.key(28,13);
    await wait(() => r.byte('Runtime.IdleCounter') && r.byte('Campaign.Island'),'load campaign');
  };
  function north() {
    assert.equal(r.map(17,31),7);
    assert.deepEqual([...r.field('World.WizardPosition')],[0,0]);
    assert.deepEqual([...r.field('World.MagePosition')],[0,0]);
    assert.equal(field('UnlockedIslands'),1);
  }
  async function contract() {
    await key('i');
    await panel(9);
    const report = Buffer.from(r.rgb.subarray(256*640*3,296*640*3));
    assert.ok(report.some(Boolean),'Contract is visible');
    await turn('enter');
    return report;
  }
  async function save() {
    await key('s');
    if (r.map(17,31)===7 && field('Island')===4) await panel(1);
    await turn('enter');
    const bytes = Buffer.from(r.mod.FS.readFile('KB2.DAT'));
    assert.ok(bytes.includes('KB2X'));
    return bytes;
  }
  await start(S.encode(layout,plan.state.bytes,plan.veterans,plan.armies),true);
  pos(59,19);
  assert.equal(r.map(58,19),22);
  const terrain = (bank=4) => {
    const p = r.field('Runtime.PictureBanks').readUInt32LE(bank*4);
    return Buffer.from(r.mod.HEAPU8.buffer,r.ram+(p>>>16)*16+(p&65535),16*2880);
  };
  const objects = terrain(1);
  assert.ok(objects.subarray(0,13*2880).equals(resources['SUBJECT2.PIC']),'Original objects');
  assert.ok(objects.subarray(13*2880,14*2880).equals(resources['LAPSTONE.PIC']),'Frozen snow stone');
  music('RAVNOLES');
  await turn('f');
  const alpia = await contract();
  await key('left');
  await panel(8);
  await turn('enter');
  await key('left');
  await panel(2);
  await turn('enter');
  pos(59,19);
  await turn('down');
  assert.equal(ship(),1);
  await turn('n','esc');
  pos(59,20);
  await key('n');
  await key(7);
  await key('enter');
  await key('enter');
  await wait(() => hero()[0]===18 && day()===200,'weekly report and arrival');
  pos(18,32);
  north();
  music('LAPSNOW');
  assert.equal(field('Weeks'),59);
  await turn('down');
  await turn('down');
  await turn('down');
  pos(18,34);
  for (let i=0;i<3;i++) await turn('up');
  pos(18,31);
  assert.equal(r.map(18,32),14);
  assert.ok(alpia.equals(await contract()),'Same Alpia contract while visiting Lapland');
  north();
  // Check the actual terrain banks after screens that borrow them.
  const townTile = fs.readFileSync('SRC/LAPLAND/LAPCITY.PIC');
  assert.ok(terrain(0).subarray(7*2880,8*2880).equals(townTile),'Snowy Zvoncy on the map');
  const dwelling = () => terrain(0).subarray(8*2880,9*2880);
  const pyramid = fs.readFileSync('SRC/LAPLAND/LAPDWELL.PIC');
  assert.ok(dwelling().equals(pyramid),'Snowy pyramid on the map');
  const chest = () => terrain(0).subarray(10*2880,11*2880);
  const treasure = fs.readFileSync('SRC/LAPLAND/LAPCHEST.PIC');
  assert.ok(chest().equals(treasure),'Snowy treasure chest on the map');
  for (let i=0;i<5;i++) {
    const slot = 'Dwellings.4.'+i;
    assert.equal(r.map(field(slot+'.X'),field(slot+'.Y')),8,'Lapland dwelling '+i);
  }
  const fort = fs.readFileSync('SRC/LAPLAND/LAPFORT.PIC');
  assert.equal(fort.length,4*2880);
  assert.ok(terrain(0).subarray(2880,4*2880).equals(fort.subarray(0,3*2880)),'Snowy castle and frozen moat');
  assert.ok(terrain(1).subarray(2*2880,3*2880).equals(fort.subarray(3*2880)),'Closed snowy gate');
  function checkStar() {
    const gate = terrain(1).subarray(2*2880,3*2880);
    function ink(x,y) {
      let c = 0;
      for (let plane=0;plane<4;plane++)
        c = c*2 + ((gate[plane*720+y*12+(x>>3)] >> (7-(x&7))) & 1);
      return c;
    }
    assert.equal(ink(47,5),14,'Golden star');
    for (let y=13;y<=21;y++) assert.equal(ink(47,y),0,'Star on the original staff');
    for (let y=9;y<=14;y++) for (let x=48;x<=61;x++)
      assert.notEqual(ink(x,y),13,'No flag beside the star');
  }
  const forest = Buffer.from(terrain());
  for (const [i,name] of ['LAPSAND','LAPWATER','LAPWOOD','LAPMOUNT'].entries()) {
    assert.ok(terrain(i+2).equals(resources[name+'.PIC']),'Use prebuilt '+name);
  }
  await turn('v','esc');
  pos(18,31);
  assert.ok(forest.equals(terrain()),'Same winter tiles after profile');
  await key('left');
  await petition(3);
  assert.equal(field('Flags.Discovery.4.18.18'),0);
  await key(3);
  await wait(() => field('VisitedGarrisons.4')===1,'Ask about the winter castle');
  await key('enter');
  for (let x=14;x<=22;x++) for (let y=14;y<=22;y++)
    assert.equal(field('Flags.Discovery.4.'+x+'.'+y),Number(x>=15 && x<=21 && y>=15 && y<=21));
  const cached = forest.equals(terrain());
  const started = performance.now();
  await turn('esc');
  console.log('Town exit to next day:',Math.round(performance.now()-started),'ms');
  music();
  assert.ok(cached,'Keep winter tiles in memory during town visits');
  assert.ok(forest.equals(terrain()),'Same winter tiles after town');
  await key('m');
  await wait(() => pixel(264,221)===0x0000aa && [0xaa0000,0xff5555].includes(pixel(268,221)),
    'Centered Lapland town and player cursor');
  await key('i');
  await wait(() => pixel(250,171)===0xffff55 && pixel(254,171)===0xffff55,
    'The castle name starts with the letter П');
  await key('i');
  await turn('esc');
  await key('u');
  await key(4);
  await panel(2);
  await turn('esc');
  pos(18,31);
  assert.equal(field('Scrolls.3'),6);
  await turn('u',4,'enter');
  assert.equal(field('Island'),1);
  assert.equal(field('Flags.ShipOwned'),1);
  assert.equal(field('VisitedGarrisons.4'),0,'The report stays in Lapland');
  assert.ok(terrain().equals(resources['WOOD.PIC']),'Original forest on the mainland');
  assert.ok(dwelling().equals(resources['SUBJECT1.PIC'].subarray(8*2880,9*2880)),'Original mainland pyramid');
  assert.ok(chest().equals(resources['SUBJECT1.PIC'].subarray(10*2880,11*2880)),'Original mainland chest');
  await turn('u',4,'down','enter');
  assert.ok(dwelling().equals(pyramid),'Snowy pyramid after return');
  assert.ok(chest().equals(treasure),'Snowy chest after return');
  north();
  music('RAVNOLES','LAPSNOW');
  pos(16,30);
  assert.equal(r.map(18,32),14);
  await turn('right');
  await key('right');
  await panel(2);
  await turn('enter');
  assert.equal(r.map(18,30),0);
  const saved = await save();
  assert.ok(forest.equals(terrain()),'Same winter tiles after save');
  await start(saved);
  north();
  assert.equal(field('VisitedGarrisons.4'),1);
  assert.equal(field('Flags.Discovery.4.18.18'),1);
  assert.ok(forest.equals(terrain()),'Same winter tiles after reload');
  music('LAPSNOW');
  pos(18,30);
  assert.equal(r.map(18,30),0);
  assert.equal(r.map(18,32),14);
  await turn('f');
  for (const [y,steps] of [[27,3],[20,7]]) {
    for (let i=0;i<steps;i++) await turn('up');
    pos(18,y);
    await key('up');
    await panel(5);
    await turn('n');
    await fight(3);
    await turn('enter');
    assert.equal(r.map(18,y-1),0);
    assert.ok(terrain(2).equals(resources['LAPSAND.PIC']),'Winter sand restored after battle');
    music('ZASTAVA','LAPSNOW');
  }
  await turn('up');
  pos(18,19);
  await key('up');
  await panel(6);
  await turn('n');
  assert.equal(r.map(18,18),2);
  await fight(5);
  await wait(() => r.map(18,18)===18,'liberation');
  music('ZASTAVA','LAPWIN');
  await key('enter');
  await wait(() => victoryReady(r),'victory illustration');
  await sleep(100);
  const card = Buffer.from(r.rgb);
  const colors = new Set();
  assert.equal(card.length,640*350*3);
  for (let offset=0;offset<card.length;offset+=3) colors.add(card.readUIntBE(offset,3));
  assert.equal(colors.size,16);
  for (let x=0;x<640;x++) for (const y of [0,1,348,349])
    assert.equal(card.readUIntBE((y*640+x)*3,3),0xffffff,'Horizontal victory frame');
  for (let y=0;y<350;y++) for (const x of [0,1,638,639])
    assert.equal(card.readUIntBE((y*640+x)*3,3),0xffffff,'Vertical victory frame');
  const hint = 'Esc-выход';
  const font = r.field('Runtime.Font');
  const chars = new TextDecoder('ibm866').decode(Uint8Array.from({length:256},(_,i)=>i));
  for (let x=4;x<635;x++) {
    const col = (x-12)>>3;
    const code = col>=0 && col<hint.length ? chars.indexOf(hint[col]) : 32;
    for (let y=0;y<8;y++) {
      const ink = font[code*8+y] & (128>>((x-12)&7));
      assert.equal(pixel(x,5+y),ink ? 0xffffff : 0,'Victory header at '+[x,y+5]);
    }
    assert.equal(card.readUIntBE((15*640+x)*3,3),0xffffff,'Header divider');
  }
  // The facade moves as a whole. Check both niches and the inner columns clear of the tree.
  for (const [x,y,w,h] of [[80,68,58,80],[360,68,57,73],[161,59,33,20],[301,59,33,20]]) {
    for (let j=y;j<y+h;j++) {
      const source = ((j-19)*640+x)*3;
      const target = ((j+62)*640+x+72)*3;
      assert.ok(townPicture.subarray(source,source+w*3).equals(card.subarray(target,target+w*3)),
        'Town artwork in victory picture at '+[x,j]);
    }
  }
  for (const k of ['enter','up','n']) await key(k);
  await sleep(100);
  assert.ok(victoryReady(r),'Only Escape closes the victory picture');
  await checkLights(r,card);
  music();
  await turn('esc');
  music('LAPJOY');
  pos(18,19);
  checkStar();
  for (let n=0;n<6;n++) assert.equal(field('WanderingArmies.4.'+n+'.X')===255,n<4);
  await key('up');
  await panel(4);
  await turn('enter');
  const won = await save();
  assert.ok(won.includes('KB2T'));
  await turn('u',3,'down','enter');
  pos(18,19);
  await turn('u',4,'down','enter');
  pos(16,30);
  await turn('right');
  await key('down');
  await petition(2);
  await turn('esc');
  pos(17,30);
  music();
  await turn('right');
  await turn('down');
  await turn('down');
  assert.equal(ship(),1);
  await key('n');
  await key(1);
  await key('enter');
  await key('enter');
  await wait(() => field('Island')===1 && hero()[0]===3 && day()===200,'departure by ship');
  pos(3,3);
  music('RAVNOLES');
  await key('n');
  await key(7);
  await turn('esc');
  pos(3,3);
  assert.equal(ship(),1);

  await start(won);
  pos(18,19);
  music('LAPJOY');
  assert.equal(r.map(18,18),18);
  checkStar();
  await turn('u',4,'enter');
  assert.equal(field('Island'),1);
  music('RAVNOLES');
  assert.equal(field('Flags.ShipOwned'),1,'keep the parked ship');
  pos(5,32);
  assert.equal(r.map(5,33),7);
  await turn('u',4,'down','enter');
  assert.equal(field('Island'),1,'no return to the town');
  await turn('down',2,'esc');
  assert.equal(field('Flags.ShipOwned'),0);
  const gold = field('Gold');
  await turn('down',2,'esc');
  assert.equal(ship(),1);
  assert.equal(field('Gold'),gold-500);
  await start(await save());
  assert.equal(ship(),1);
  await key('n');
  await key(7);
  await turn('esc');
  assert.equal(field('Island'),1);
  // The permanent award survives the event, departure and a second save.
  for (const arrow of ['left','right']) {
    const before = hero();
    await key('v');
    await wait(() => r.field('Runtime.PictureFileName').includes('STATUS.PIC') &&
      pixel(364,177)===0xffffff && pixel(330,193)===0xffffff,'New Year award');
    await sleep(80);
    assert.equal(pixel(364,205),0x00aa00,'Fir branches below the star');
    assert.equal(pixel(338,174),0,'No selection brackets for one award');
    assert.equal(pixel(364,215),0,'No selection pointer for one award');
    await turn(arrow);
    assert.deepEqual(hero(),before,'Closing the profile never moves the hero');
    assert.equal(ship(),1);
  }
  assert.equal(r.errors.length,0);
  console.log('PASS Lapland stone, sea, teleports, three battles, victory, both exits and save continuity');
}

play(process.argv[2]).then(() => process.exit(0),err => {console.error(err);process.exit(1);});
