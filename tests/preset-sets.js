const source=readFile('static/app.js');
function element(){return {children:[],value:'',checked:false,append(...items){this.children.push(...items);},replaceChildren(){this.children=[];},setAttribute(){}};}
const elements={};
const $=id=>elements[id] || (elements[id]=element());
const requests=[];
const setup=new Function('$','document','localStorage','send','post','status','confirm','prompt',`
  ${source.slice(source.indexOf('let presetNames'),source.indexOf('let liveEnabled'))}
  const liveEnabled=true,ready=true; let held=null;
  const stop=async()=>{};
  ${source.slice(source.indexOf('function presetLabel'),source.indexOf('const keys ='))}
`);
setup($,{createElement:element},{getItem(){return null;},setItem(){}},async data=>requests.push(data),async(path,data)=>{
  requests.push({path,...data});
  if(path==='/api/preset-add') return {preset_layout:{sunday:[0,1,2,3,4,5,12],sonlight:[6,7,8,9,10,11]}};
  return {};
},()=>{},()=>true,()=> 'Stage');
const firstButton=()=> $('presets').children[0].children[0];
async function test(){
  if($('presets').children.length!==6) throw Error('Six presets expected');
  $('preset-set').value='sonlight'; $('preset-set').onchange();
  if(requests.length) throw Error('Switching sets must not send camera commands');
  await firstButton().onclick();
  if(requests[0].profile!=='sonlight' || requests[0].preset!==0 || requests[0].action!=='recall') throw Error('Recall must select Sonlight');
  await $('presets').children[0].children[1].onclick();
  if(firstButton().textContent!=='Stage') throw Error('Sonlight name must update');
  $('preset-set').value='sunday'; $('preset-set').onchange();
  if(firstButton().textContent!=='Preset 1') throw Error('Sunday name must stay independent');
  $('save-mode').checked=true; await firstButton().onclick();
  if(requests[2].profile!=='sunday' || requests[2].action!=='save') throw Error('Save must select Sunday');
  await $('add-preset').onclick();
  if($('presets').children.length!==7 || requests[3].path!=='/api/preset-add') throw Error('Add must create a seventh preset');
  if(requests[3].action) throw Error('Adding a preset must not move or save the camera');
  await $('presets').children[6].children[0].onclick();
  if(requests[4].preset!==6 || requests[4].profile!=='sunday') throw Error('New preset must use its set and index');
  print('Preset switching, separate labels, save/recall, and Add preset checks passed');
}
test().catch(error=>{print(error); quit(1);});
