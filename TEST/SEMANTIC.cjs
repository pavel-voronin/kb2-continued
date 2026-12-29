const assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path'),{execFile}=require('node:child_process');
const exec=require('node:util').promisify(execFile);
const {sourceLayout,ROOT}=require('../TOOLS/scenarios/headless.cjs'),S=require('../TOOLS/scenarios/semantic.cjs');
const exe=path.join(ROOT,'WEB/.build/dev/build/SRC/DIST/KB2.EXE');
const layout=sourceLayout(exe);
const {readRelease}=require('../WEB/prepare-page.cjs');
const release=readRelease(fs.readFileSync(path.join(ROOT,'CHANGELOG.md'),'utf8'));
const strings=new TextDecoder('ibm866').decode(fs.readFileSync(exe));
const credits='KB2, версия '+release.version;
assert.ok(strings.includes(String.fromCharCode(credits.length)+credits),'Compiled credits must match CHANGELOG.md');
const blank=new S.State(layout,Buffer.alloc(layout.campaign.size));
blank.put('Island',1);blank.put('Hero',{x:20,y:20});blank.put('Difficulty',6);blank.put('Days',200);blank.put('UnlockedIslands',1);
blank.put('Army',{$all:{species:100,count:0}});blank.put('Mutants',{$all:{defense:10,cost:{price:10}}});
blank.put('Castles',{$all:{$all:{species:{$all:100}}}});blank.put('WanderingArmies',{$all:{$all:{species:{$all:100}}}});
const spec={version:1,id:'test',title:'Проверка'},base=blank.bytes;
const compile=patch=>S.compile(layout,base,{...spec,...patch});
const {protectBootSleep}=require('../TOOLS/scenarios/headless.cjs'),mock={},calls=[];let ready=false;const finish=protectBootSleep(mock,()=>ready);mock.sync_sleep=wake=>{calls.push('async');wake();};mock.sync_sleep(()=>calls.push('boot'));assert.deepEqual(calls,['boot']);ready=true;mock.sync_sleep(()=>calls.push('game'));finish();mock.sync_sleep(()=>calls.push('normal'));assert.deepEqual(calls,['boot','async','game','async','normal']);
const frame=require('../TOOLS/scenarios/frame.cjs'),rgb=Buffer.alloc(640*350*3,7),animated=Buffer.from(rgb);animated[(152*640+528)*3]=1;animated[(211*640+623)*3]=1;assert.deepEqual(frame.normalize(rgb,['magic']),frame.normalize(animated,['magic']));animated[(150*640+510)*3]=1;assert.notDeepEqual(frame.normalize(rgb,['magic']),frame.normalize(animated,['magic']));assert.throws(()=>frame.normalize(rgb,['anything']),/mask/);
const art=require('../TOOLS/scenarios/art.cjs'),tile=Buffer.from(Array.from({length:2880},(_,i)=>i%256)),original=Buffer.from(tile);art.mirror(tile);assert.notDeepEqual(tile,original);art.mirror(tile);assert.deepEqual(tile,original);
assert.deepEqual(S.coverage(layout).uncovered,[]);assert.equal(S.coverage(layout).fields,71);
assert.deepEqual(S.decode(layout,S.encode(layout,base)).bytes,base,'Campaign packing round trip');
const saved=compile({hero:{veteranMask:512},veterans:{wizards:8,castles:{5:{5:16}}}});
const decoded=S.decode(layout,S.encode(layout,base,saved.veterans));
const armySection=Buffer.from([75,66,50,65,1,1,...Array(13).fill(0),16]);
for(const veterans of [undefined,saved.veterans]){
  const bytes=Buffer.concat([S.encode(layout,base,veterans),armySection]);
  const loaded=S.decode(layout,bytes);
  assert.deepEqual(loaded.armies,armySection);
  assert.deepEqual(S.encode(layout,loaded.bytes,loaded.veterans,loaded.armies),bytes);
  assert.deepEqual(S.compile(layout,loaded,spec).armies,armySection);
}
const updated=S.compile(layout,decoded,{...spec,veterans:{castles:{1:{1:2}}}});
assert.deepEqual([...updated.veterans],[0,2,8,2,...Array(23).fill(0),16]);
assert.equal(decoded.veterans[3],0);
assert.equal(compile({hero:{damageBonus:1000}}).veterans.readUInt16LE(),0);
const mixed={active:[{species:5,count:2}],reserve:[{species:10,count:1}]};
const trained=compile({army:mixed,hero:{veteranMask:33},
  world:{castles:{1:{2:{species:[5,10,100,100,100],counts:[2,1,0,0,0]}}}},
  veterans:{wizards:8,castles:{1:{2:3}}}});
const source=S.decode(layout,S.encode(layout,trained.state.bytes,trained.veterans));
const rebuild=patch=>S.compile(layout,source,{...spec,...patch}).veterans;
assert.equal(rebuild({army:{active:[],reserve:[]}}).readUInt16LE(),0);
const replaced={army:{active:[{species:6,count:2}]},
  world:{castles:{1:{2:{species:{0:100},counts:{0:0,1:5}}}}}};
const inherited=rebuild(replaced);
assert.equal(inherited.readUInt16LE(),32);
assert.equal(inherited[2],8);
assert.equal(inherited[4],2);
assert.equal(rebuild({army:{army:{0:{count:9}}}}).readUInt16LE(),33);
assert.equal(rebuild({...replaced,hero:{veteranMask:1}}).readUInt16LE(),1);
assert.deepEqual(rebuild({}),trained.veterans);
for(const [seed,mask] of [[0,1],[16,32]]){
  const plan=compile({army:mixed,hero:{damageBonus:1000},seed});
  assert.equal(plan.veterans.readUInt16LE(),mask);
  assert.equal(plan.state.get('DamageBonus'),0);
}
const legacy=compile({army:mixed}).state;
legacy.put('DamageBonus',513);
for(const section of [undefined,Buffer.alloc(saved.veterans.length),saved.veterans]){
  const src=S.decode(layout,S.encode(layout,legacy.bytes,section));
  const plan=S.compile(layout,src,{...spec,seed:16});
  assert.equal(plan.veterans.readUInt16LE(),section?.readUInt16LE()??32);
  assert.equal(plan.state.get('DamageBonus'),0);
}
assert.equal(compile({army:mixed,hero:{damageBonus:513,veteranMask:0}}).veterans.readUInt16LE(),0);
assert.ok(S.groups.hero.includes('VeteranMask')&&!S.groups.hero.includes('DamageBonus'));
assert.deepEqual(S.groups.veterans,['Wizards','Castles']);
assert.throws(()=>compile({veterans:{castles:{1:{1:32}}}}));
assert.throws(()=>compile({veterans:{wanderingArmies:{}}}));
const full=compile({
  hero:{hero:{x:30,y:31},difficulty:'hard',leadership:100000,veteranMask:33},
  economy:{gold:500000,income:400,cargo:{'ЖЕМЧУГ':8},carpenters:9,woodcutters:4,stonecutters:3,diggers:2},
  army:{active:[{species:'ЭЛЬФЫ',count:20}],reserve:[{species:'ДРАКОНЫ',count:2}],siegeEngineOwned:true,mutants:{25:{name:'ТЕСТ',weeks:7,appearance:5,shots:8,retaliations:2,flies:true,defense:80,attack:20}}},
  magic:{magicPower:20,scrolls:{'МОРОЗ':3},scrollCapacity:50,spellAvailable:{$all:true},hiddenSpellIsland:3,hiddenSpellPosition:{x:10,y:20},guardianSpecies:{$all:100}},
  progress:{unlockedIslands:5,localMapOwned:{1:true},visitedGarrisons:{1:16},visitedDwellings:{5:129},relics:{2:{owned:true}},contracts:{1:{1:{island:2,slot:3}}}},
  ancientMaps:{1:true,3:true},calendar:{weeks:8,days:1,extraDays:200},
  world:{map:{1:{12:{12:'water'}}},towns:{1:{1:{x:15,y:15,workers:{1:4}}}}},
  ship:{shipOwned:true,ship:{x:12,y:12},shipIsland:1,shipBackground:48},
  runtime:{goodsStock:{$all:20},goodsBuyPrices:{$all:100},workerRestockPhase:false},roamers:{timeStopAccumulated:200}
});
for(const [field,value]of Object.entries({'Hero.X':30,'Hero.Y':31,Difficulty:4,Gold:500000,'Cargo.7':8,'Army.0.Species':5,'Army.5.Species':23,'Flags.ArmyAvailable':1,'Flags.SiegeEngineOwned':1,'Mutants.25.Cost.Price':1287,'Mutants.25.Flags':200,'Scrolls.10':3,'Flags.SpellAvailable.7':1,MapParts:2,'Map.1.15.15':7,'Map.1.12.12':48,'Flags.ShipOwned':1}))assert.equal(full.state.get(field),value,field);
assert.equal(full.state.get('VisitedGarrisons.1'),16);
assert.equal(full.state.get('VisitedDwellings.5'),129);
assert.equal(full.live['Runtime.GoodsStock'].length,7);assert.equal(full.live['Runtime.WorkerRestockPhase'][0],0);
assert.deepEqual(S.decode(layout,S.encode(layout,full.state.bytes)).bytes,full.state.bytes);
const removed=compile({world:{wanderingArmies:{1:{0:{x:255}}}}});assert.equal(removed.state.get('WanderingArmies.1.0.X'),255);
const relocated=compile({world:{castles:{1:{1:{x:10,y:11}}}}});assert.equal(relocated.state.get('Map.1.9.11'),1);assert.equal(relocated.state.get('Map.1.10.11'),2);assert.equal(relocated.state.get('Map.1.11.11'),3);
const random=require('../TOOLS/scenarios/random.cjs');assert.equal(random.wizard(36).seed,670952883);for(const [name,id]of Object.entries(random.offers))assert.equal(random.wizard(random.forOffer(name)).offer,id);
for(const [patch,pattern]of [
  [{economy:{goold:2}},/Unknown/],[{economy:{gold:-1}},/gold/],
  [{army:{active:[{species:'НЕИЗВЕСТНЫЕ',count:1}]}},/creature/],
  [{army:{active:[{species:1,count:0}]}},/count/],
  [{progress:{localMapOwned:{0:true}}},/1..5/],
  [{progress:{localMapOwned:{1:1}}},/boolean/],
  [{ancientMaps:{1:true},progress:{mapParts:0}},/contradicts/],
  [{location:{position:{x:20,y:20},near:{kind:'wizard'}}},/Choose/],
  [{view:{kind:'dialog',target:'wizard',offer:'ancientMap'}},/relations/],
  [{view:{kind:'near',target:'toString'}},/Unknown/],
  [{runtime:{picturePage:0}},/Unknown/],[{world:{map:{1:{66:{0:0}}}}},/0..65/],
  [{army:{mutants:{25:{appearance:30}}}},/0..24/],
  [{world:{towns:{1:{1:{x:20,y:20}},2:{x:20,y:20}}}},/Unknown|object|index/]
])assert.throws(()=>compile(patch),pattern);
const battle=compile({army:{active:[{species:'ЭЛЬФЫ',count:40}]},view:{kind:'battle',target:'army',slot:0},battle:{enemies:[{species:'СКЕЛЕТЫ',count:15},{species:'ЗОМБИ',count:10}],player:{0:{shots:1,hitPoints:300,initialCount:40}},poison:{0:2},cyclopsResists:2}});
assert.equal(battle.state.get('WanderingArmies.1.0.Species.0'),3);assert.equal(battle.state.get('WanderingArmies.1.0.Counts.1'),10);
console.log('PASS semantic fields, packing, all domains, names, derived state and rejection checks');
async function checkBattleRepaint(run,file){
  const {wait}=require('../TOOLS/scenarios/headless.cjs');
  await run.load(fs.readFileSync(file));
  const cursor=x=>wait(()=>frame.blackBattleCursor(run.rgb,{x,y:0}),'cursor at '+x+',0');
  await cursor(0);
  assert.equal(run.field('Runtime.BattleField')[3*5],32);
  // Compare the enemy cell with its native redraw after the cursor leaves it.
  function enemyTile(){
    const rows=[];
    for(let y=32;y<92;y++){
      const start=(y*run.width+32+3*96)*3;
      rows.push(run.rgb.subarray(start,start+96*3));
    }
    return Buffer.concat(rows);
  }
  const initial=enemyTile();
  for(let x=1;x<=4;x++){run.key(77);await cursor(x);}
  assert.ok(initial.equals(enemyTile()),'Enemy tile differs before and after cursor redraw');
}
async function loadPosition(run,snapshot){
  const {wait}=require('../TOOLS/scenarios/headless.cjs');
  await run.load(snapshot);
  async function key(scan,ascii=0){
    const tick=run.frames;
    run.key(scan,ascii);
    await wait(()=>run.keyboardEmpty()&&run.frames>tick,'game input '+scan);
  }
  return {key,wait};
}
function fieldTile(run,dx,dy){
  const rows=[];
  for(let y=152+dy*60;y<212+dy*60;y++){
    const start=(y*run.width+216+dx*96)*3;
    rows.push(run.rgb.slice(start,start+96*3));
  }
  return Buffer.concat(rows);
}
function encounterOpen(run){
  return run.rgb.slice(240*640*3,(240*640+500)*3).filter(c=>c===255).length>1300;
}
async function checkArmyApproach(run,file){
  const {Headless,sleep}=require('../TOOLS/scenarios/headless.cjs');
  const {key,wait}=await loadPosition(run,fs.readFileSync(file));
  const {cleanBase}=require('../TOOLS/scenarios/assemble.cjs');
  const sightings=world=>S.decode(layout,cleanBase(world)).armies;
  assert.deepEqual(sightings(run),Buffer.from([75,66,50,65,1,3,...Array(14).fill(0)]),'Both armies in the restored scenario base');
  const tile=(x,y)=>fieldTile(run,x,y);
  const hero=tile(0,0),enemy=tile(1,-1),mage=tile(2,-2);
  const days=run.byte('Campaign.Days');
  assert.equal(run.map(11,9),5);
  assert.equal(run.map(8,10),5);
  assert.equal(run.map(12,8),28);
  await key(75);
  await wait(()=>run.map(9,10)===5&&encounterOpen(run),'encounter dialog');
  assert.deepEqual(run.summary().hero,[10,10]);
  assert.ok(tile(0,0).equals(hero),'The knight must be alone in the center');
  assert.ok(tile(1,-1).equals(enemy),'The rear army must remain visible beside the knight');
  assert.ok(tile(2,-2).equals(mage),'The mage behind the army must remain visible');
  assert.ok(tile(-1,0).equals(enemy),'The other army must block the selected square');
  await key(49,110);
  const cursor=()=>frame.blackBattleCursor(run.rgb,{x:0,y:0});
  await wait(cursor,'forced battle after N');
  for(let turn=0;turn<14&&!run.byte('Runtime.BattleResult');turn++){
    await key(18,101);
    await sleep(250);
    await wait(()=>cursor()||run.byte('Runtime.BattleResult'),'next round');
  }
  assert.equal(run.byte('Runtime.BattleResult'),1,'victory');
  await key(28,13);
  // The center can be visible before the last column has been redrawn.
  await wait(()=>run.byte('Campaign.Days')===days-1&&tile(0,0).equals(hero)&&tile(2,-2).equals(mage),'back to the same map');
  function checkSurvivor(world){
    const st=new S.State(world.layout,world.field('Campaign'));
    assert.deepEqual(world.summary().hero,[10,10]);
    assert.equal(st.get('WanderingArmies.1.1.X'),255);
    assert.equal(world.map(9,10),0);
    assert.equal(world.map(10,10),0,'An army remained under the hero after victory');
    assert.deepEqual(['X','Y'].map(k=>st.get('WanderingArmies.1.0.'+k)),[11,9]);
    assert.equal(world.map(11,9),5);
    assert.ok(fieldTile(world,1,-1).equals(enemy),'The surviving army must be visible');
  }
  checkSurvivor(run);
  const remaining=sightings(run);
  assert.deepEqual(remaining,Buffer.from([75,66,50,65,1,1,...Array(14).fill(0)]),'Only the surviving army remains known');
  assert.deepEqual([...run.field('World.MagePosition')],[12,8]);
  assert.ok(tile(2,-2).equals(mage));
  await key(31,115);
  await wait(()=>run.mod.FS.analyzePath('KB2.DAT').exists&&encounterOpen(run),'quick save');
  const baseBytes=Buffer.from(run.mod.FS.readFile('KB2.DAT'));
  await key(28,13);
  await wait(()=>run.byte('Campaign.Days')===days-2&&!encounterOpen(run),'back from save');
  await key(75);
  await wait(()=>run.summary().hero[0]===9,'the rear army must not jump across the hero');
  assert.equal(run.map(10,10),5);
  assert.equal(run.map(11,9),28);
  const restored=await Headless.start(require('../TOOLS/scenarios/assemble.cjs').game(),{baseBytes});
  restored.key(28,13);
  await wait(()=>restored.byte('Runtime.IdleCounter')>0&&restored.byte('Campaign.Island')===1,'continue game');
  await wait(()=>fieldTile(restored,1,-1).equals(enemy),'surviving army after loading');
  checkSurvivor(restored);
  assert.deepEqual(sightings(restored),remaining,'The scenario base and the game save agree');
  restored.key(75);
  await wait(()=>restored.summary().hero[0]===9,'first step after loading');
  assert.equal(restored.map(10,10),5);
}
async function checkTunnelReturn(run,file){
  const {key,wait}=await loadPosition(run,fs.readFileSync(file));
  // Use the restored frame. The emulator can update only part of a tile during a move.
  assert.equal(run.map(12,26),5);
  const guard=fieldTile(run,2,0),rider=fieldTile(run,0,0);
  await key(72);
  await wait(()=>run.byte('Campaign.Days')===199&&run.map(11,26)===5&&run.summary().hero[1]===25,'approach the tunnel');
  await wait(()=>fieldTile(run,1,1).equals(guard),'guard on approach');
  await key(75);
  await wait(()=>run.byte('Campaign.Days')===198&&run.summary().hero[1]===45&&run.map(10,25)===5,'guard at the tunnel exit');
  await key(75);
  await wait(()=>encounterOpen(run)&&fieldTile(run,0,0).equals(rider)&&fieldTile(run,0,-1).equals(guard),
    'rider at the tunnel exit with the guard one tile above');
  assert.deepEqual(run.summary().hero,[10,25]);
  assert.equal(run.map(10,25),0,'The returning hero must not overlap the guard');
  assert.equal(run.map(10,24),5);
  const state=new S.State(run.layout,run.field('Campaign'));
  assert.deepEqual(['X','Y'].map(k=>state.get('WanderingArmies.1.1.'+k)),[10,24]);
  assert.equal(run.byte('Campaign.Days'),198);
  await key(49,110);
  await wait(()=>frame.blackBattleCursor(run.rgb,{x:0,y:0}),'N starts the forced battle');
}
async function checkBlockedStep(run,file){
  const {key,wait}=await loadPosition(run,fs.readFileSync(file));
  const days=run.byte('Campaign.Days'),enemy=fieldTile(run,1,-1);
  await key(71);
  await wait(()=>run.byte('Campaign.Days')===days-1&&fieldTile(run,1,-1).equals(enemy),'step into water');
  assert.deepEqual(run.summary().hero,[10,10]);
  assert.equal(run.map(10,10),0,'A failed step into water must not hide an army under the hero');
  assert.equal(run.map(11,9),5);
  assert.ok(fieldTile(run,1,-1).equals(enemy));
  await key(75);
  await wait(()=>run.summary().hero[0]===9,'walk away from the water');
  assert.equal(run.map(10,10),5);
}
async function checkCrossing(run,file,kind,follow=false){
  const {key,wait}=await loadPosition(run,fs.readFileSync(file));
  const hero=fieldTile(run,0,0),actor=fieldTile(run,1,-1),days=run.byte('Campaign.Days');
  const random=require('../TOOLS/scenarios/random.cjs');
  let seed=0;
  while(Math.floor(random.random(seed,79).value/10)!==6)seed++;
  run.seed(seed);
  await key(75);
  await wait(()=>run.map(9,10)===5&&encounterOpen(run),'army blocks path');
  assert.ok(fieldTile(run,0,0).equals(hero),kind+' overlaps the hero before the answer');
  await key(49,110);
  await wait(()=>run.byte('Campaign.Days')===days-1&&!encounterOpen(run)&&fieldTile(run,1,-1).equals(actor),'refuse battle');
  assert.equal(run.map(10,10),0);
  assert.ok(fieldTile(run,0,0).equals(hero));
  assert.ok(fieldTile(run,1,-1).equals(actor));
  assert.deepEqual([...run.field('World.'+kind+'Position')],[11,9]);
  if(follow){
    const army=fieldTile(run,-1,0);
    // The wizard uses the first random value. The mage steps east on the second.
    while(Math.floor(random.random(random.next(seed),79).value/10)!==3)seed++;
    run.seed(seed);
    await key(73);
    await wait(()=>run.byte('Campaign.Days')===days-2&&run.summary().hero[0]===11,'follow the mage');
    assert.deepEqual([...run.field('World.MagePosition')],[12,9]);
    assert.deepEqual(run.summary().hero,[11,9]);
    assert.equal(run.map(10,10),5,'The army must follow when the mage leaves');
    assert.equal(run.map(9,10),0);
    const st=new S.State(run.layout,run.field('Campaign'));
    assert.deepEqual(['X','Y'].map(k=>st.get('WanderingArmies.1.0.'+k)),[10,10]);
    await wait(()=>fieldTile(run,-1,1).equals(army),'army at the previous hero position');
    await key(71);
    await wait(()=>run.byte('Campaign.Days')===days-3,'next step after pursuit');
    assert.deepEqual(run.summary().hero,[10,8]);
    assert.equal(run.map(11,9),5);
    assert.equal(run.map(10,10),0);
    return;
  }
  await key(81);
  await wait(()=>run.summary().hero[1]===11,'step away after refusal');
  assert.deepEqual(run.summary().hero,[11,11]);
}
async function checkShore(run,file){
  const {key,wait}=await loadPosition(run,fs.readFileSync(file));
  const days=run.byte('Campaign.Days');
  assert.equal(run.map(10,9),0);
  assert.equal(run.map(11,9),5);
  await key(72);
  await wait(()=>encounterOpen(run),'shore encounter');
  assert.deepEqual(run.summary().hero,[10,10],'landed before answering');
  assert.equal(run.byte('Runtime.HeroOnShip'),1);
  assert.equal(run.map(10,9),5);
  await key(49,110);
  await wait(()=>run.byte('Campaign.Days')===days-1&&!encounterOpen(run),'decline from ship');
  await key(75);
  await wait(()=>run.byte('Campaign.Days')===days-2,'sail away');
  assert.deepEqual(run.summary().hero,[9,10]);
  assert.equal(run.map(10,10),61);
  assert.equal(run.byte('Runtime.HeroOnShip'),1);
}
async function checkMageLanding(run,file){
  const random=require('../TOOLS/scenarios/random.cjs');
  for(const event of [0,2,1,6]){
    const {key,wait}=await loadPosition(run,fs.readFileSync(file));
    const days=run.byte('Campaign.Days');
    assert.equal(run.byte('Runtime.HeroOnShip'),1);
    assert.equal(run.map(10,9),0);
    let seed=1;
    while(Math.floor(random.random(random.next(seed),119).value/10)!==event)seed++;
    run.seed(seed);
    await key(72);
    await wait(()=>encounterOpen(run),'mage intercepts landing');
    await key(1,27);
    await wait(()=>run.byte('Campaign.Days')===days-1&&!encounterOpen(run),'after the spell');
    const st=new S.State(layout,run.field('Campaign'));
    assert.equal(run.byte('Runtime.HeroOnShip'),0,'Still aboard after mage event '+event);
    assert.equal(st.get('Flags.ShipOwned'),event===6?0:1);
    assert.equal(st.get('Map.1.10.10'),event===6?61:14);
    assert.equal(run.map(...run.summary().hero),0);
    if(event===0||event===6){
      assert.deepEqual(run.summary().hero,[10,9]);
      await key(80);
      await wait(()=>run.byte('Campaign.Days')===days-2,'step back toward the ship');
      assert.deepEqual(run.summary().hero,event===6?[10,9]:[10,10]);
      assert.equal(run.byte('Runtime.HeroOnShip'),event===6?0:1);
    }else if(event===1)assert.notEqual(run.summary().island,1);
    else assert.notDeepEqual(run.summary().hero,[10,9]);
  }
}
async function checkSummonAfterDeposit(run,file){
  const {key,wait}=await loadPosition(run,fs.readFileSync(file));
  const army=()=>new S.State(layout,run.field('Campaign'));
  await key(15,9);await key(2,49);await key(1,27);
  await wait(()=>!army().get('Flags.ArmyAvailable'),'last stack in garrison');
  assert.equal(run.number('Veterans.Player'),0);
  assert.equal(run.field('Veterans.Castles')[1],2);
  await key(22,117);await key(6,53);await key(28,13);
  await wait(()=>army().get('Flags.ArmyAvailable'),'summoned army');
  assert.equal(army().get('Army.0.Count'),15);
  assert.equal(run.number('Veterans.Player'),0);
  await key(77);await key(21,121);
  await wait(()=>frame.blackBattleCursor(run.rgb,{x:0,y:0}),'summoned peasants can fight');
  assert.equal(run.field('Runtime.BattleField')[0],112);
}
async function reserveBattle(run,snapshot){
  const {key,wait}=await loadPosition(run,snapshot);
  const {base}=require('../TOOLS/scenarios/combat.cjs').bind(run);
  const combat=()=>new S.State({...layout,campaign:layout.battle},Buffer.from(run.mod.HEAPU8.buffer,base,layout.battle.size));
  return {combat,key,wait};
}
async function checkReserveTurn(run,file){
  const {combat,key,wait}=await reserveBattle(run,fs.readFileSync(file));
  const shots=combat().get('Enemy.0.Shots');
  await key(31,115);
  for(let i=0;i<5;i++)await key(77);
  for(let i=0;i<3;i++)await key(80);
  await key(28,13);
  const cursor=()=>frame.blackBattleCursor(run.rgb,{x:0,y:0});
  await wait(()=>!combat().get('CanMove.1')&&cursor(),'druid fired');
  await key(30,97);await key(2,49);await key(2,49);await key(3,50);await key(1,27);
  await wait(()=>combat().get('Player.0.Species')===10&&cursor(),'druid back on field');
  assert.equal(run.number('Veterans.Player'),1,'veteran status follows the druid');
  assert.equal(combat().get('Enemy.0.Shots'),shots-1,'enemy must act before the druid shoots again');
}
async function checkReserveShot(run,file){
  const snapshot=fs.readFileSync(file),turns=[];
  for(const move of [false,true]){
    const {combat,key,wait}=await reserveBattle(run,snapshot);
    await key(30,97);await key(15,9);await key(2,49);await key(1,27);
    await wait(()=>combat().get('Uncontrolled.2')&&frame.blackBattleCursor(run.rgb,{x:0,y:0}),'uncontrolled reserve');
    if(move)await key(50,109);
    await key(31,115);await key(80);await key(80);await key(28,13);
    const cursor=y=>frame.blackBattleCursor(run.rgb,{x:0,y});
    await wait(()=>combat().get('Player.2.Species')===100&&(cursor(0)||cursor(1)),'cursor after shot');
    const after=combat();
    turns.push([after.get('PlayerCount'),after.get('ReadyPlayerCount'),after.get('CanMove.1'),cursor(1)]);
  }
  assert.deepEqual(turns,[[2,1,1,true],[2,1,1,true]],'S and M S must leave the second stack ready');
}
async function testNative(){
  const ix=process.argv.indexOf('--base'),nativeBase=process.argv[ix+1];if(ix<0||!nativeBase)throw Error('Native checks need --base <cached campaign>');
  const native=fs.readFileSync(nativeBase),decoded=S.decode(layout,native);
  assert.deepEqual(S.encode(layout,decoded.bytes,decoded.veterans,decoded.armies),native);
  assert.equal(decoded.veterans.subarray(-5).filter(Boolean).length,1,'One veteran castle on island 5');
  const campaign=new S.State(layout,decoded);
  // Scenarios that test an encounter or continued movement own one open tile.
  const grass=(island,x,y)=>({map:{[island]:{[x]:{[y]:'grass'}}}});
  function castleApproach(slot){
    const x=campaign.get('Castles.1.'+slot+'.X'),y=campaign.get('Castles.1.'+slot+'.Y');
    return grass(1,x,y+1);
  }
  const entrance=castleApproach(2),castleX=campaign.get('Castles.1.2.X'),castleY=campaign.get('Castles.1.2.Y');
  entrance.map[1][castleX+1]={[castleY+1]:'guardian'};
  const heroX=campaign.get('Hero.X'),heroY=campaign.get('Hero.Y');
  const worldExit=grass(campaign.get('Island'),heroX,heroY<64?heroY+1:heroY-1);
  const temporary=fs.mkdtempSync(path.join(os.tmpdir(),'kb2-semantic-'));
  // Keep other armies from the base campaign out of the next turn.
  const armySlots=()=>Array.from({length:21},()=>({x:255}));
  const cases=[
    {id:'tunnel-return',title:'Возвращение через подземный ход',seed:36,hero:{leadership:10000,heading:true},
      army:{active:[{species:0,count:100}],reserve:[],enemyGrace:0},
      calendar:{days:200,extraDays:0},location:{island:1,position:{x:10,y:26}},view:{kind:'world'},
      // Keep fog off the right edge of the guard at (12,26) in the initial frame.
      progress:{discovery:{1:{13:{25:true,26:true,27:true}}}},
      world:{map:{1:{9:{25:0},10:{24:0,25:0,26:0,27:0},11:{26:0,45:0},12:{26:0,45:0}}},
        underground:{1:{1:{x:9,y:25},2:{x:11,y:45}}},wanderingArmies:{1:{...armySlots(),
          1:{x:12,y:26,species:[0,1,100,100,100],counts:[20,20,0,0,0]}}}}},
    {id:'approach',title:'Две армии',seed:36,hero:{leadership:10000,heading:true},
      army:{active:[{species:0,count:100}],reserve:[],enemyGrace:0},
      location:{island:1,position:{x:10,y:10}},view:{kind:'world'},
      roamers:{magePosition:{x:12,y:8}},
      world:{map:{1:{8:{10:0},9:{10:0},10:{10:0},11:{9:0},12:{8:28}}},wanderingArmies:{1:{...armySlots(),
        0:{x:11,y:9,species:[0,1,100,100,100],counts:[20,20,0,0,0]},
        1:{x:8,y:10,species:[0,1,100,100,100],counts:[20,20,0,0,0]}}}}},
    ...['blocked','cross-mage','cross-wizard','landing','shore'].map(id=>{
      const aboard=id==='landing'||id==='shore',wizard=id==='cross-wizard';
      const map={8:{10:0},9:{9:id==='blocked'?61:0,10:id==='shore'?61:0},10:{9:0,10:aboard?61:0,11:0},11:{9:0,10:0,11:0}};
      const armies=armySlots(),roamers={};
      if(id==='cross-mage'){
        map[12]={9:0};
        map[10][8]=0;
      }
      const right=id==='blocked'||id==='shore';
      if(id!=='landing')armies[0]={x:right?11:8,y:right?9:10,species:[0,1,100,100,100],counts:[20,20,0,0,0]};
      if(!right){
        const y=9;
        map[11][y]=wizard?12:28;
        roamers[wizard?'wizardPosition':'magePosition']={x:11,y};
      }
      return {id,title:id,seed:36,hero:{leadership:10000,heading:true},roamers,
        army:{active:[{species:0,count:100}],reserve:[],enemyGrace:0},
        calendar:{days:200,extraDays:0},location:{island:1,position:{x:10,y:10}},view:{kind:'world'},
        world:{map:{1:map},wanderingArmies:{1:armies}},
        ...(aboard?{ship:{shipBackground:61,ship:{x:10,y:10},shipHeading:1,shipOwned:true,shipIsland:1},runtime:{heroOnShip:true}}:{})};
    }),
    {id:'summon',title:'Призыв после передачи последнего отряда',seed:36,
      hero:{leadership:10000,veteranMask:1},army:{active:[{species:10,count:1}],reserve:[]},
      world:{...entrance,wanderingArmies:{1:{$all:{x:255}}},castles:{1:{2:{owned:true,species:[5,100,100,100,100],counts:[20,0,0,0,0]}}}},
      magic:{magicPower:1,scrolls:{4:1},spellAvailable:{4:true},guardianSpecies:[0,1,100,100,100],guardianCounts:[1,1,0,0,0]},
      view:{kind:'dialog',target:'castle',slot:2,section:'garrison'}},
    {id:'reserve-turn',title:'Право хода при перестановке через резерв',seed:36,
      hero:{leadership:1000,veteranMask:2},army:{active:[{species:6,count:5},{species:10,count:1}],reserve:[]},
      world:{map:{1:{6:{19:'guardian'}}}},view:{kind:'battle',target:'guardian'},
      battle:{enemies:[{species:5,count:2}],cursor:{x:0,y:1}}},
    {id:'reserve-shot',title:'Выстрел по неподконтрольному резерву',seed:36,
      hero:{leadership:1000,leadershipBonus:0},army:{active:[{species:25,count:10},{species:6,count:1}],reserve:[{species:0,count:501}],
        mutants:{25:{name:'МУРЛАНТЫ',weeks:7,appearance:5,shots:2,defense:18,attack:400,movement:2}}},
      world:{map:{1:{6:{19:'guardian'}}}},view:{kind:'battle',target:'guardian'},
      battle:{enemies:[{species:0,count:250}],terrain:{'0,2':'clear'},cursor:{x:0,y:0}}},
    {id:'empty-cursor',title:'Курсор на пустой клетке после ухода драконов',seed:36,
      hero:{leadership:100},army:{active:[{species:'ДРАКОНЫ',count:5}],reserve:[]},
      world:{map:{1:{6:{19:'guardian'}}}},view:{kind:'battle',target:'guardian'},
      battle:{enemies:[{species:'ВИТЯЗИ',count:100}]}},
    {id:'repaint',title:'Витязи в верхнем ряду',seed:36,hero:{leadership:10000},army:{active:[{species:'ДРАКОНЫ',count:1},{species:'ВИТЯЗИ',count:5}],reserve:[]},
      world:{map:{1:{6:{19:'guardian'}}}},view:{kind:'battle',target:'guardian'},
      battle:{enemies:[{species:'ВИТЯЗИ',count:100}],enemy:{0:{position:{x:3,y:0}}},terrain:{'3,0':'clear'},cursor:{x:0,y:0}}},
    {id:'world',title:'Составное состояние',hero:{leadership:100000},economy:{gold:123456,cargo:{'ЖЕМЧУГ':5},carpenters:4},army:{active:[{species:'ЭЛЬФЫ',count:40}],reserve:[{species:'ДРАКОНЫ',count:1}],siegeEngineOwned:true},magic:{magicPower:12,scrolls:{'МОРОЗ':2},spellAvailable:{$all:true}},progress:{localMapOwned:{1:true},relics:{2:{owned:true}}},calendar:{weeks:12,days:1,extraDays:8},ship:{shipOwned:true},world:worldExit,view:{kind:'world'}},
    {id:'town',title:'Рынок города',economy:{gold:9000},runtime:{goodsStock:{$all:1},goodsBuyPrices:{$all:100},goodsSellPrices:{$all:90}},view:{kind:'dialog',target:'town',slot:1,section:'goods'}},
    {id:'castle',title:'Карта замка куплена',economy:{gold:9000},progress:{localMapOwned:{1:true}},world:castleApproach(1),view:{kind:'dialog',target:'castle',slot:1}},
    {id:'battle',title:'Бой с ограниченным боезапасом',hero:{leadership:100000},army:{active:[{species:'ЭЛЬФЫ',count:40}],reserve:[]},view:{kind:'battle',target:'army',slot:0},battle:{enemies:[{species:'СКЕЛЕТЫ',count:15},{species:'ЗОМБИ',count:10}],player:{0:{shots:1,hitPoints:300,initialCount:40}},poison:{0:2},cyclopsResists:2}},
    {id:'battle-field',title:'Бой двух отрядов с резервом',hero:{leadership:100000},army:{active:[{species:'ЭЛЬФЫ',count:40},{species:'ДРАКОНЫ',count:2}],reserve:[{species:'СКЕЛЕТЫ',count:20}]},magic:{magicPower:12,scrolls:{'МОРОЗ':2}},view:{kind:'battle',target:'army',slot:0},battle:{enemies:[{species:'СКЕЛЕТЫ',count:15},{species:'ЗОМБИ',count:10}]}},
    {id:'single',title:'Бой с одним отрядом',hero:{leadership:100000},army:{active:[{species:'ЭЛЬФЫ',count:40}],reserve:[]},view:{kind:'battle',target:'army',slot:0},battle:{enemies:[{species:'СКЕЛЕТЫ',count:15}],player:{0:{shots:0,position:{x:1,y:0}}},enemy:{0:{position:{x:4,y:4}}},terrain:{'3,2':'forest'}}},
    {id:'siege',title:'Осада',hero:{leadership:100000},army:{active:[{species:'ЭЛЬФЫ',count:40}],reserve:[]},world:castleApproach(2),view:{kind:'battle',target:'castle',slot:2},battle:{enemies:[{species:'СКЕЛЕТЫ',count:15},{species:'ЗОМБИ',count:10}]}},
    {id:'guardian',title:'Стражи заклинания',hero:{leadership:100000},army:{active:[{species:'ЭЛЬФЫ',count:40}],reserve:[]},world:{map:{1:{6:{19:'guardian'}}}},view:{kind:'battle',target:'guardian'},battle:{enemies:[{species:'СКЕЛЕТЫ',count:15},{species:'ЗОМБИ',count:10}]}},
    {id:'mage',title:'Чёрный маг',view:{kind:'dialog',target:'mage'}},
    {id:'offer',title:'Предложение волшебника',progress:{wizardRelations:{1:5}},view:{kind:'dialog',target:'wizard',offer:'transmute'}},
    {id:'ritual',title:'Мастерская ритуального камня',hero:{difficulty:'impossible'},army:{active:[{species:'ЭЛЬФЫ',count:20},{species:'ДРАКОНЫ',count:1}]},magic:{magicPower:12,ritualPower:40,spellAvailable:{$all:true},ritualStoneIsland:1,ritualStonePosition:{x:6,y:19}},world:{map:{1:{6:{19:'stone'}}}},view:{kind:'dialog',target:'ritualStone'}},
  ];
  try{
    const selected=process.argv.includes('--case')?process.argv[process.argv.indexOf('--case')+1].split(','):cases.map(c=>c.id);
    const pending=cases.filter(item=>selected.includes(item.id));
    const cpus=os.availableParallelism();
    const parallel=Math.min(cpus,6,Math.max(3,Math.floor(cpus/2)));
    async function runCase(item){
      const file=path.join(temporary,item.id+'.recipe.json');
      fs.writeFileSync(file,JSON.stringify({version:1,...item}));
      const command=[path.join(ROOT,'TOOLS/scenarios/assemble.cjs'),'--directory',temporary,'--base',nativeBase,'--spec',file];
      try{
        const {stdout}=await exec(process.execPath,command,{windowsHide:true,timeout:90000,maxBuffer:4*1024*1024});
        process.stdout.write(stdout);
      }catch(error){
        process.stdout.write(error.stdout||'');
        throw new Error(item.id+': '+(error.stderr||error.message),{cause:error});
      }
    }
    while(pending.length){
      // Join the whole batch before deleting its shared temporary directory.
      const results=await Promise.allSettled(pending.splice(0,parallel).map(runCase));
      const failure=results.find(result=>result.status==='rejected');
      if(failure)throw failure.reason;
    }
    if(['tunnel-return','approach','landing','shore','blocked','cross-mage','cross-wizard','summon','repaint','empty-cursor','reserve-shot','reserve-turn'].some(id=>selected.includes(id))){
      const {Headless,wait}=require('../TOOLS/scenarios/headless.cjs');
      const run=await Headless.start(require('../TOOLS/scenarios/assemble.cjs').game());
      if(selected.includes('tunnel-return'))await checkTunnelReturn(run,path.join(temporary,'tunnel-return.sav'));
      if(selected.includes('approach'))await checkArmyApproach(run,path.join(temporary,'approach.sav'));
      if(selected.includes('shore'))await checkShore(run,path.join(temporary,'shore.sav'));
      if(selected.includes('landing'))await checkMageLanding(run,path.join(temporary,'landing.sav'));
      if(selected.includes('blocked'))await checkBlockedStep(run,path.join(temporary,'blocked.sav'));
      if(selected.includes('cross-mage')){
        const file=path.join(temporary,'cross-mage.sav');
        await checkCrossing(run,file,'Mage');
        await checkCrossing(run,file,'Mage',true);
      }
      if(selected.includes('cross-wizard'))await checkCrossing(run,path.join(temporary,'cross-wizard.sav'),'Wizard');
      if(selected.includes('summon'))await checkSummonAfterDeposit(run,path.join(temporary,'summon.sav'));
      if(selected.includes('reserve-turn'))await checkReserveTurn(run,path.join(temporary,'reserve-turn.sav'));
      if(selected.includes('reserve-shot'))await checkReserveShot(run,path.join(temporary,'reserve-shot.sav'));
      if(selected.includes('repaint'))await checkBattleRepaint(run,path.join(temporary,'repaint.sav'));
      if(selected.includes('empty-cursor')){
        await run.load(fs.readFileSync(path.join(temporary,'empty-cursor.sav')));
        await wait(()=>frame.blackBattleCursor(run.rgb,{x:0,y:0}),'cursor on the vacated cell');
        assert.equal(run.field('Runtime.BattleField')[0],0);
        assert.equal(require('../TOOLS/scenarios/combat.cjs').bind(run).state.get('Uncontrolled.0'),1);
      }
    }
    console.log('PASS native multi-domain world, town market, castle and configured combat');
  }finally{assert.ok(path.resolve(temporary).startsWith(path.resolve(os.tmpdir())+path.sep));fs.rmSync(temporary,{recursive:true,force:true});}
}
if(process.argv.includes('--native'))testNative().then(()=>process.exit(0)).catch(error=>{console.error(error.message);process.exit(1);});
