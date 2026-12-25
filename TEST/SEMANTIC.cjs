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
assert.deepEqual(S.coverage(layout).uncovered,[]);assert.equal(S.coverage(layout).fields,69);
assert.deepEqual(S.decode(layout,S.encode(layout,base)).bytes,base,'Campaign packing round trip');
const saved=compile({hero:{veteranMask:512},veterans:{wizards:8,castles:{5:{5:16}}}});
const decoded=S.decode(layout,S.encode(layout,base,saved.veterans));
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
  progress:{unlockedIslands:5,localMapOwned:{1:true},relics:{2:{owned:true}},contracts:{1:{1:{island:2,slot:3}}}},
  ancientMaps:{1:true,3:true},calendar:{weeks:8,days:1,extraDays:200},
  world:{map:{1:{12:{12:'water'}}},towns:{1:{1:{x:15,y:15,workers:{1:4}}}}},
  ship:{shipOwned:true,ship:{x:12,y:12},shipIsland:1,shipBackground:48},
  runtime:{goodsStock:{$all:20},goodsBuyPrices:{$all:100},workerRestockPhase:false},roamers:{timeStopAccumulated:200}
});
for(const [field,value]of Object.entries({'Hero.X':30,'Hero.Y':31,Difficulty:4,Gold:500000,'Cargo.7':8,'Army.0.Species':5,'Army.5.Species':23,'Flags.ArmyAvailable':1,'Flags.SiegeEngineOwned':1,'Mutants.25.Cost.Price':1287,'Mutants.25.Flags':200,'Scrolls.10':3,'Flags.SpellAvailable.7':1,MapParts:2,'Map.1.15.15':7,'Map.1.12.12':48,'Flags.ShipOwned':1}))assert.equal(full.state.get(field),value,field);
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
  assert.deepEqual(S.encode(layout,decoded.bytes,decoded.veterans),native);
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
  const cases=[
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
    const parallel=Math.min(3,os.availableParallelism());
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
    if(['summon','repaint','empty-cursor','reserve-shot','reserve-turn'].some(id=>selected.includes(id))){
      const {Headless,wait}=require('../TOOLS/scenarios/headless.cjs');
      const run=await Headless.start(require('../TOOLS/scenarios/assemble.cjs').game());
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
