'use strict';
const campaignSize=27729;
const itemHeader=[75,66,50,1]; // KB2, version 1
const extendedSize=campaignSize+itemHeader.length+5*21;

const shipBlock=[75,66,50,83,1]; // KB2S, version 1
const islands=5, castlesPerIsland=5;
const veteranHeader=[75,66,50,86,1,islands]; // KB2V, hero word, wizard bits, castle masks
const veteranDataSize=3+islands*castlesPerIsland;
const veteranSize=veteranHeader.length+veteranDataSize;
const oldSizes=[campaignSize,extendedSize,campaignSize+shipBlock.length,extendedSize+shipBlock.length];
const priorSizes=oldSizes.concat(oldSizes.map(size=>size+veteranSize));
const armyHeader=[75,66,50,65,1]; // KB2A, 21 known army slots per island
const armySize=armyHeader.length+islands*3;
const campaignSizes=priorSizes.concat(priorSizes.map(size=>size+armySize));

function armySection(bytes){
  return priorSizes.includes(bytes.length-armySize)?bytes.subarray(bytes.length-armySize):undefined;
}

function validCampaign(bytes){
  if(!campaignSizes.includes(bytes.length))return false;
  const armies=armySection(bytes);
  if(armies){
    if(!armyHeader.every((value,i)=>armies[i]===value))return false;
    for(let i=armyHeader.length+2;i<armySize;i+=3)if(armies[i]>31)return false;
    bytes=bytes.subarray(0,bytes.length-armySize);
  }
  if(!oldSizes.includes(bytes.length)){
    const start=bytes.length-veteranSize;
    if(!veteranHeader.every((value,i)=>bytes[start+i]===value) ||
       bytes[start+veteranHeader.length+1]>3 || bytes.subarray(start+veteranHeader.length+2).some(mask=>mask>31))return false;
    bytes=bytes.subarray(0,start);
  }
  if(bytes.length===campaignSize+shipBlock.length || bytes.length===extendedSize+shipBlock.length){
    const start=bytes.length-shipBlock.length;
    if(!shipBlock.every((value,i)=>bytes[start+i]===value))return false;
    bytes=bytes.subarray(0,start);
  }
  return bytes.length===campaignSize || (bytes.length===extendedSize &&
    itemHeader.every((value,i)=>bytes[campaignSize+i]===value) &&
    bytes.subarray(campaignSize+itemHeader.length).every(tile=>tile===0 || tile===9 || tile===10));
}

if(typeof module!=='undefined')module.exports={veteranHeader,veteranDataSize,islands,castlesPerIsland,validCampaign};

function campaignStore(mode,bytes){
  return new Promise((resolve,reject)=>{
    const open=indexedDB.open('kb2.saves',1);
    open.onupgradeneeded=()=>open.result.createObjectStore('campaigns');
    open.onerror=()=>reject(open.error);
    open.onsuccess=()=>{
      const db=open.result;
      try {
        const tx=db.transaction('campaigns',bytes?'readwrite':'readonly');
        const store=tx.objectStore('campaigns');
        const request=bytes?store.put(bytes,mode):store.get(mode);
        tx.oncomplete=()=>resolve(request.result);
        tx.onabort=()=>reject(tx.error);
      } catch(error){reject(error);}
      finally {db.close();}
    };
  });
}

class SaveFilesClient {
  static async startupFile(mode){
    try {
      const contents=await campaignStore(mode);
      if(contents instanceof Uint8Array && validCampaign(contents))
        return {path:'KB2.DAT',contents};
    } catch(error){console.warn('Не удалось прочитать сохранение из браузера.',error);}
  }
  constructor({ci,mode,hasSave,isCurrent,onExit}) {
    this.mode=mode;this.importing=false;
    // Continue enters the game without a file write. New and Import write KB2.DAT.
    this.playing=false;
    this.menuChoice=hasSave?0:null;
    this.difficulty=false;
    this.ci=ci;this.isCurrent=isCurrent;this.onExit=onExit;
    this.closed=false;this.selecting=false;this.quickSave=false;
    this.downloads=Promise.resolve();
    this.input=document.createElement('input');
    this.input.type='file';this.input.accept='.kb2,.dat';this.input.hidden=true;
    document.body.append(this.input);
    this.input.addEventListener('cancel',()=>{this.selecting=false;this.focusGame();});
    this.input.addEventListener('change',()=>this.importFile());
    ci.events().onMessage((type,message)=>{
      if(this.closed || !isCurrent() || type!=='log' || !message.startsWith('[kb2-files]'))return;
      const action=message.slice(11);
      if(action==='load-request')this.chooseFile();
      else if(action==='game-exit')onExit();
      else if(action.startsWith('saved:')) {
        const file=action.slice(6).replace(/\\/g,'/').replace(/^C:\//i,'');
        this.playing=true;
        const imported=file==='KB2.DAT' && this.importing;
        this.importing=false;
        const download=(file==='KB2.DAT' && this.quickSave) || /\.KB2$/i.test(file);
        this.quickSave=false;
        if(download || imported)this.downloads=this.downloads.then(()=>this.save(file,download)).catch(error=>this.report(error));
      }
    });
    ci.sendBackendEvent({type:'wc-trigger-event',event:'kb2_files:1'});
  }
  noteKey(code,down) {
    if(!down)return;
    if(this.playing){
      // Another key can arrive before DOS closes KB2.DAT.
      if(code===83)this.quickSave=true;
      return;
    }
    if(this.menuChoice===null)return;
    if(this.difficulty){
      if(code===256 && this.mode==='continued')this.difficulty=false;
    } else if(code===264 || code===322){ // Down or keypad 2
      this.menuChoice=(this.menuChoice+1)%3;
    } else if(code===265 || code===328){ // Up or keypad 8
      this.menuChoice=(this.menuChoice+2)%3;
    } else if((code===257 || code===335) && this.menuChoice!==2){
      this.playing=this.menuChoice===(this.mode==='classic'?1:0);
      this.difficulty=!this.playing;
    }
  }
  focusGame() { if(!this.closed && this.isCurrent())document.querySelector('#screen').focus({preventScroll:true}); }
  report(error) { if(!this.closed && this.isCurrent()){window.alert(error.message);this.focusGame();} }
  chooseFile() {
    if(this.selecting)return;
    this.selecting=true;this.quickSave=false;this.input.value='';
    this.input.click();
  }
  async importFile() {
    try {
      const file=this.input.files[0];
      if(!file || this.closed || !this.isCurrent())return;
      if(!campaignSizes.includes(file.size))throw new Error('Неверный размер сохранения KB2.');
      const bytes=new Uint8Array(await file.arrayBuffer());
      if(!validCampaign(bytes))throw new Error('Неверное расширение сохранения KB2.');
      if(this.closed || !this.isCurrent())return;
      await this.ci.fsWriteFile('WEBGAME.KB2',bytes);
      if(this.closed || !this.isCurrent())return;
      this.importing=true;
      this.ci.sendBackendEvent({type:'wc-trigger-event',event:'kb2_load_ready'});
      this.ci.simulateKeyPress(257);
    } catch(error) { this.report(error); }
    finally { this.selecting=false;this.focusGame(); }
  }
  async save(file,download) {
    if(!this.isCurrent())return;
    if(file.startsWith('/') || file.split('/').includes('..'))throw new Error('Некорректное имя сохранения.');
    const bytes=await this.ci.fsReadFile(file);
    if(!this.isCurrent())return;
    if(!validCampaign(bytes))throw new Error('Игра записала сохранение неполностью. Файл не выгружен.');
    if(download)this.download(file,bytes);
    try {await campaignStore(this.mode,bytes);}
    catch(error){console.warn('Не удалось записать сохранение в браузер.',error);}
  }
  download(file,bytes) {
    const url=URL.createObjectURL(new Blob([bytes],{type:'application/octet-stream'}));
    const link=document.createElement('a');link.href=url;link.download=file.split('/').pop();
    document.body.append(link);link.click();link.remove();
    setTimeout(()=>URL.revokeObjectURL(url),1000);
  }
  async dispose() { this.closed=true;this.input.remove();await this.downloads; }
}
