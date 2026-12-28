const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const assert=require('node:assert/strict'),crypto=require('node:crypto');
const {spawnSync}=require('node:child_process');
const root=path.resolve(__dirname,'..');
const {unzipSync}=require(path.join(root,'WEB/node_modules/fflate'));
const readRelease=require('../WEB/prepare-page.cjs').readRelease;
const {EpsonPrintStream,printPageSvg}=require('../WEB/print.js');
// KB2.FNT has glyphs for printable ASCII and Russian letters except Yo.
const historyLines=fs.readFileSync(path.join(root,'CHANGELOG.md'),'utf8').split(/\r?\n/);
readRelease(historyLines.join('\n'));
for(const [index,line] of historyLines.entries()){
  assert.doesNotMatch(line,/['`]/,`CHANGELOG.md:${index+1}: use straight double quotes only`);
  const invalid=line.match(/[^ -~А-Яа-я]/u);
  if(invalid)assert.fail(`CHANGELOG.md:${index+1}: KB2.FNT cannot display U+${invalid[0].codePointAt(0).toString(16).toUpperCase()}`);
}
function testGameViewport(){
  const html=fs.readFileSync(path.join(root,'WEB/index.html'),'utf8');
  const [,width,height]=html.match(/<canvas id="canvas" width="(\d+)" height="(\d+)"/);
  const canvas={width:+width,height:+height,getContext:()=>({})};
  const style={setProperty(){}},viewport={style:{},clientWidth:960,clientHeight:720};
  const elements={'#canvas':canvas,'#viewport':viewport,'#screen':{style},'#aspect':{value:'ega'},'#player':{style},'#release-data':{textContent:'{}'}};
  const startup=elements['#startup-screen']={dataset:{}};
  const page=require('../WEB/prepare-page.cjs');
  const rendered=page.renderHtml(html,'{}',fs.readFileSync(path.join(root,'WEB/assets/startup.png')),'test','test');
  const tag=rendered.match(/<img id="startup-screen"[^>]+>/)[0];
  for(const [,key,value] of tag.matchAll(/data-(classic|continued)="([^"]+)"/g))startup.dataset[key]=value;
  const document={querySelector:id=>elements[id],querySelectorAll:()=>[],body:{classList:{contains:()=>false}}};
  const sandbox=require('node:vm').createContext({document,URL,window:{location:{href:'http://localhost/'}},ChangelogWindow:class{}});
  const app=fs.readFileSync(path.join(root,'WEB/app.js'),'utf8');
  require('node:vm').runInContext(app.slice(0,app.indexOf('const fullscreenDisplay')),sandbox);
  function check(mode,aspect,full,w,h,cssWidth,cssHeight){
    document.fullscreenElement=full?elements['#player']:null;
    elements['#aspect'].value=aspect;
    require('node:vm').runInContext(`mode='${mode}';fit()`,sandbox);
    assert.deepEqual([canvas.width,canvas.height],[w,h],mode+' game canvas');
    const png=startup.src.startsWith('data:')?Buffer.from(startup.src.split(',')[1],'base64')
      :fs.readFileSync(path.join(root,'WEB',startup.src.split('?')[0]));
    assert.deepEqual([png.readUInt32BE(16),png.readUInt32BE(20)],[w,h],mode+' startup raster');
    assert.equal(parseFloat(style.width),cssWidth);
    assert.equal(parseFloat(style.height),cssHeight);
  }
  check('continued','ega',false,640,350,640,480);
  check('continued','square',false,640,350,640,350);
  check('continued','ega',true,640,350,960,720);
  check('classic','square',false,600,330,600,330);
  viewport.clientWidth=320;
  check('continued','ega',false,640,350,320,240);
}
testGameViewport();
async function testBrowserSaves(){
  const saves=new Map(),downloads=[];
  const element=()=>({addEventListener(){},remove(){},focus(){},click(){downloads.push(this.download)}});
  const context={
    document:{createElement:element,body:{append(){}},querySelector:element},
    URL,Blob,Uint8Array,setTimeout:fn=>fn(),console,
  };
  const Client=require('node:vm').runInNewContext(fs.readFileSync(path.join(root,'WEB/save-files.js'),'utf8')+'\nSaveFilesClient',context);
  context.campaignStore=async (mode,bytes)=>bytes?saves.set(mode,bytes):saves.get(mode);
  let emit,bytes;
  const ci={events:()=>({onMessage:fn=>emit=fn}),sendBackendEvent(){},simulateKeyPress(){},
    fsReadFile:async()=>bytes,fsWriteFile:async()=>{}};
  const open=mode=>new Client({ci,mode,hasSave:saves.has(mode),isCurrent:()=>true,onExit(){}});
  const saved=name=>emit('log','[kb2-files]saved:'+name);
  assert.equal(await Client.startupFile('continued'),undefined);
  const quick=open('continued');
  bytes=new Uint8Array(27729).fill(1);
  saved('KB2.DAT'); // A new campaign does not replace an explicit save.
  await quick.downloads;
  assert.equal(saves.size,0);
  quick.noteKey(83,true);
  quick.noteKey(83,false);
  quick.noteKey(262,true); // Right arrow before DOS closes the file.
  quick.noteKey(257,true); // Enter can also arrive before the notification.
  saved('KB2.DAT');
  await quick.downloads;
  assert.deepEqual(downloads,['KB2.DAT']);
  assert.equal(saves.get('continued'),bytes);
  saved('KB2.DAT'); // One key press must not authorize a second download.
  await quick.dispose();
  const previous=await Client.startupFile('continued');
  assert.equal(previous?.path,'KB2.DAT');
  assert.equal(previous.contents,bytes);
  assert.equal(await Client.startupFile('classic'),undefined);
  const menu=open('continued');
  for(const key of [83,264,257,83,257])menu.noteKey(key,true);
  bytes=new Uint8Array(27729).fill(4);
  saved('KB2.DAT');
  await menu.dispose();
  assert.equal(saves.get('continued')[0],1,'S in the menu must not replace a saved campaign');
  assert.deepEqual(downloads,['KB2.DAT']);
  const classic=open('classic');
  bytes=new Uint8Array(27729).fill(2);
  saved('C:\\HERO.KB2');
  await classic.dispose();
  assert.equal(saves.get('classic'),bytes);
  const load=open('continued');
  bytes=new Uint8Array(27729).fill(3);
  load.input.files=[{size:bytes.length,arrayBuffer:async()=>bytes.buffer}];
  await load.importFile();
  saved('KB2.DAT');
  await load.dispose();
  assert.equal((await Client.startupFile('continued')).contents,bytes);
  assert.equal((await Client.startupFile('classic')).contents[0],2);
  assert.deepEqual(downloads,['KB2.DAT','HERO.KB2']);
  for(const [mode,keys] of [['continued',[264,257,256,265,257]],['classic',[322,335]]]){
    const resumed=open(mode);
    for(const key of [...keys,83,257])resumed.noteKey(key,true);
    bytes=new Uint8Array(27729).fill(5);
    saved('KB2.DAT');
    await resumed.dispose();
    assert.equal(saves.get(mode),bytes);
  }
  assert.deepEqual(downloads,['KB2.DAT','HERO.KB2','KB2.DAT','KB2.DAT']);
  for(const mode of ['continued','classic']){
    const extended=open(mode);
    bytes=new Uint8Array(27729+109);
    bytes.set([75,66,50,1,9],27729);
    bytes[bytes.length-1]=10;
    extended.input.files=[{size:bytes.length,arrayBuffer:async()=>bytes.buffer}];
    await extended.importFile();
    assert.equal(extended.importing,true);
    saved('KB2.DAT');
    await extended.dispose();
    assert.equal((await Client.startupFile(mode)).contents,bytes);
    for(const offset of [-1,27729,27732,27733]){
      const invalid=offset<0?bytes.slice(0,-1):bytes.slice();
      if(offset>=0)invalid[offset]=255;
      saves.set(mode,invalid);
      assert.equal(await Client.startupFile(mode),undefined);
    }
  }
  for(const items of [false,true]){
    const client=open('continued');
    bytes=new Uint8Array(27729+(items?109:0)+5);
    if(items)bytes.set([75,66,50,1,9],27729);
    bytes.set([75,66,50,83,1],bytes.length-5);
    client.input.files=[{size:bytes.length,arrayBuffer:async()=>bytes.buffer}];
    await client.importFile();
    assert.equal(client.importing,true);
    saved('KB2.DAT');
    await client.downloads;
    assert.equal((await Client.startupFile('continued')).contents,bytes);
    await client.save('SHIP.KB2',true);
    assert.equal(downloads.at(-1),'SHIP.KB2');
    await client.dispose();
    for(const offset of [-5,-2,-1]){
      const invalid=bytes.slice();
      invalid[bytes.length+offset]=255;
      saves.set('continued',invalid);
      assert.equal(await Client.startupFile('continued'),undefined);
    }
  }
  for(const items of [false,true])for(const ship of [false,true]){
    const start=27729+(items?109:0)+(ship?5:0);
    bytes=new Uint8Array(start+34);
    if(items)bytes.set([75,66,50,1,9],27729);
    if(ship)bytes.set([75,66,50,83,1],start-5);
    bytes.set([75,66,50,86,1,5,255,3,31],start);
    saves.set('continued',bytes);
    assert.equal((await Client.startupFile('continued')).contents,bytes);
    for(const index of [start,start+4,start+5,start+33]){
      const bad=bytes.slice();bad[index]=32;
      saves.set('continued',bad);
      assert.equal(await Client.startupFile('continued'),undefined);
    }
  }
  for(const items of [false,true])for(const ship of [false,true])for(const veterans of [false,true]){
    const end=27729+(items?109:0)+(ship?5:0)+(veterans?34:0);
    bytes=new Uint8Array(end+20);
    if(items)bytes.set([75,66,50,1,9],27729);
    if(ship)bytes.set([75,66,50,83,1],27729+(items?109:0));
    if(veterans)bytes.set([75,66,50,86,1,5,255,3,31],end-34);
    bytes.set([75,66,50,65,1,255,255,31],end);
    bytes[end+19]=16;
    saves.set('continued',bytes);
    assert.equal((await Client.startupFile('continued')).contents,bytes);
  }
  saves.set('classic',new Uint8Array(1));
  assert.equal(await Client.startupFile('classic'),undefined);
  console.log('PASS: separate browser saves, imports, downloads and startup files.');
}
testBrowserSaves().catch(error=>{console.error(error);process.exitCode=1;});
// Graphic bytes resembling ESC, BEL and FF are data, even across read chunks.
const printer=new EpsonPrintStream(),printed=[];
const printFixture=Uint8Array.from([7,14,0x90,0x80,13,10,27,65,8,27,75,4,0,128,7,12,27,13,10,12]);
for(const byte of printFixture)printed.push(...printer.push(Uint8Array.of(byte)));
assert.equal(printed.length,1);
assert.equal(printed[0].text.length,2);
assert.deepEqual([...printed[0].bands[0].bytes],[128,7,12,27]);
assert.equal(printed[0].bands[0].y,12);
assert.equal(printed[0].text[1].x,12);
const image=printPageSvg(printed[0]);
assert.equal(image.title,'РА');
assert.ok(image.svg.includes('M0 12h1v1h-1z'));
assert.ok(image.svg.includes('scale(1.2 1)'));
assert.equal(new EpsonPrintStream().push(Uint8Array.of(7,65,7,66,12,12)).length,2);
assert.equal(new EpsonPrintStream().push(printFixture.subarray(0,15)).length,0);
const markdown='# History\n## 2.0.0 - 2026-11-12\n- New\n## 1.2.3 - 2026-11-11\n- Target\n```md\n## 1.2.3 - 2026-11-11\n```\n';
assert.deepEqual(readRelease(markdown,'v1.2.3'),{version:'1.2.3',date:'2026-11-11'});
assert.equal(readRelease(markdown).version,'2.0.0');
assert.throws(()=>readRelease(markdown,'v9.9.9'));
assert.throws(()=>readRelease(markdown+'\n## 1.2.3 - 2026-11-11\n- Duplicate','v1.2.3'));
assert.equal(readRelease('## 1.0.0-rc.1 - 2026-11-11','v1.0.0-rc.1').version,'1.0.0-rc.1');
const temp=fs.mkdtempSync(path.join(os.tmpdir(),'kb2-web-test-'));
try {
  const web=path.join(temp,'WEB'),input=path.join(temp,'GAME');
  fs.cpSync(path.join(root,'WEB'),web,{recursive:true,filter:p=>!['dist','node_modules','.build'].includes(path.relative(path.join(root,'WEB'),p).split(path.sep)[0])});
  fs.writeFileSync(path.join(temp,'CHANGELOG.md'),markdown);
  fs.mkdirSync(input);
  const classic=fs.readFileSync(path.join(web,'assets/classic.jsdos'));
  for(const [name,bytes] of Object.entries(unzipSync(classic)))if(/\.(EXE|FNT|PIC)$/.test(name))fs.writeFileSync(path.join(input,name),bytes);
  const music=Buffer.from('packed music fixture');
  fs.mkdirSync(path.join(input,'MUSIC'));
  fs.writeFileSync(path.join(input,'MUSIC/RAVNOLES.MUS'),music);
  const town=Buffer.from('packed town fixture');
  fs.writeFileSync(path.join(input,'MUSIC/TOWN.MUS'),town);
  const battle=Buffer.from('packed battle fixture');
  fs.writeFileSync(path.join(input,'MUSIC/ZASTAVA.MUS'),battle);
  const exe=Buffer.from('MZ continued release packaging fixture');fs.writeFileSync(path.join(input,'KB2.EXE'),exe);
  const build=tag=>spawnSync(process.execPath,[path.join(web,'build.cjs'),'--game-dir',input,'--tag',tag],{encoding:'utf8',env:{...process.env,NODE_PATH:path.join(root,'WEB/node_modules'),GITHUB_SHA:'fixture-sha'}});
  const result=build('v1.2.3');assert.equal(result.status,0,result.stderr);
  const out=path.join(web,'dist');
  const data=JSON.parse(fs.readFileSync(path.join(out,'version.json')));
  assert.equal(data.version,'1.2.3');assert.equal(data.commit,'fixture-sha');
  assert.equal(data.continuedExeSha256,crypto.createHash('sha256').update(exe).digest('hex'));
  const continued=unzipSync(fs.readFileSync(path.join(out,'games/continued.jsdos')));
  assert.deepEqual(continued['KB2.EXE'],new Uint8Array(exe));
  assert.deepEqual(continued['MUSIC/RAVNOLES.MUS'],new Uint8Array(music));
  assert.deepEqual(continued['MUSIC/TOWN.MUS'],new Uint8Array(town));
  assert.deepEqual(continued['MUSIC/ZASTAVA.MUS'],new Uint8Array(battle));
  assert.deepEqual(fs.readFileSync(path.join(out,'games/classic.jsdos')),classic);
  assert.equal(fs.readFileSync(path.join(out,'CHANGELOG.md'),'utf8'),markdown);
  assert.ok(fs.existsSync(path.join(out,'vendor/licenses/GPL-2.0.txt')));
  assert.ok(fs.existsSync(path.join(out,'vendor/save-files.patch')));
  const html=fs.readFileSync(path.join(out,'index.html'),'utf8');assert.ok(html.includes('"version":"1.2.3"'));assert.ok(!html.includes('{{'));
  assert.deepEqual(fs.readFileSync(path.join(out,'assets/continued-startup.png')),fs.readFileSync(path.join(web,'assets/continued-startup.png')));
  const pageData=JSON.parse(html.match(/<script type="application\/json" id="release-data">(.*?)<\/script>/s)[1]);
  assert.match(pageData.dosboxConf,/\[sblaster\]\noplmode=opl3/);
  assert.match(pageData.dosboxConf,/\nmixer fm 600 \/noshow\n/);
  assert.match(pageData.dosboxConf,/parallel1=file append:.*print\.prn timeout:1000 addFF/);
  assert.ok(html.includes('src="print.js?v='));assert.ok(fs.existsSync(path.join(out,'print.js')));
  assert.ok(!html.includes('/__scenarios/'));
  assert.doesNotMatch(html,/http:\/\/127\.0\.0\.1:5175\/|Лаборатория/);
  assert.ok(!fs.existsSync(path.join(out,'scenarios')));
  assert.ok(!fs.readFileSync(path.join(out,'vendor/wdosbox-x.js'),'utf8').includes('kb2-scenario'));
  assert.ok(!fs.readFileSync(path.join(out,'vendor/wdosbox-x.js'),'utf8').includes('kb2-snapshot'));
  assert.notEqual(build('v9.9.9').status,0);assert.equal(fs.readFileSync(path.join(out,'index.html'),'utf8'),html);
  fs.appendFileSync(path.join(web,'runtime/vendor/wdosbox-x.js'),'tampered');assert.notEqual(build('v1.2.3').status,0);
  console.log('PASS: release selection, fixed classic, exact continued EXE, metadata, licenses, invalid tag/runtime fail before replacing output.');
} finally {
  if(!path.resolve(temp).startsWith(path.join(path.resolve(os.tmpdir()),'kb2-web-test-')))throw Error('Unexpected test cleanup path');
  fs.rmSync(temp,{recursive:true,force:true});
}
