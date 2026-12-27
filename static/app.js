const $ = id => document.getElementById(id);
let presetNames = {};
const presetSets={sunday:{name:'Sunday Service',offset:0},sonlight:{name:'Sonlight',offset:6}};
let presetLayout={sunday:[0,1,2,3,4,5],sonlight:[6,7,8,9,10,11]};
let activeSet='sunday';
try {const saved=localStorage.getItem('ptz-preset-set'); if(presetSets[saved]) activeSet=saved;} catch(_) {}
let liveEnabled=false;
let commandQueue=Promise.resolve();
const clientId=Array.from(crypto.getRandomValues(new Uint8Array(16)),n=>n.toString(16).padStart(2,'0')).join('');
let commandOrder=0;
let token = '', held = null, timer = null, busy = false, ready = false;
function normalizeBridge(raw) {
  const value=String(raw || '').trim().replace(/\/+$/,'');
  if(!value) return '';
  try {
    const parsed=new URL(value);
    if(parsed.protocol!=='http:' && parsed.protocol!=='https:') return '';
    return parsed.origin + parsed.pathname.replace(/\/+$/,'');
  } catch(_) {return '';}
}
let apiBase='';
try {
  const queryBridge=new URLSearchParams(location.search).get('bridge');
  if(queryBridge!==null) {
    apiBase=normalizeBridge(queryBridge);
    if(apiBase) localStorage.setItem('ptz-bridge-url',apiBase);
    else localStorage.removeItem('ptz-bridge-url');
  } else {
    apiBase=normalizeBridge(localStorage.getItem('ptz-bridge-url'));
  }
} catch(_) {}
const apiUrl = path => apiBase + path;
if($('bridge-url')) $('bridge-url').value=apiBase;
const speed = () => Number($('speed').value);
const zoomSpeed = () => Number($('zoom-speed').value);
const status = message => { $('status').textContent = message; };
async function post(path, data) {
  if (!ready) return;
  const response = await fetch(apiUrl(path), {method:'POST', headers:{'Content-Type':'application/json','X-PTZ-Token':token}, body:JSON.stringify(data)});
  const result = await response.json();
  if (!response.ok) throw new Error(result.error || 'Request failed');
  status(result.event); return result;
}
async function send(data) {
  if(!liveEnabled) {status('Live control is OFF — turn it on to control the camera'); return;}
  if(data.action==='recall') {
    if(!slowPresetSupported) {status('Reopen PTZ Local.app and refresh Safari to load slow HTTP presets.'); return;}
    data={...data,preset_speed:Number($('preset-speed').value)};
  }
  const message={...data,client:clientId,order:++commandOrder};
  // Stop bypasses queued motion; the server rejects any older delayed requests.
  const request=data.action==='stop'?post('/api/command',message):commandQueue.then(()=>post('/api/command',message));
  commandQueue=request.catch(()=>{});
  try {
    const result=await request;
    return result;
  }
  catch(error) {status(error.message); held=null; clearInterval(timer);}
}

function stop() {
  zoomPointer=null;
  held = null; clearInterval(timer);
  if($('stick')) $('stick').style.transform='translate(0px, 0px)';
  document.querySelectorAll('.active').forEach(button => button.classList.remove('active'));
  return send({action:'stop'});
}
async function pulse() {
  if (busy || !held) return;
  const selectedSpeed=held.action==='zoom'?zoomSpeed():Math.max(1,Math.round((held.distance ?? 1)*speed()));
  busy = true; await send({...held, speed:selectedSpeed}); busy = false;
}
function start(data, button) {
  if (!ready || !liveEnabled || held) return;
  held = data; button?.classList.add('active'); pulse(); timer = setInterval(pulse, 180);
}
let zoomPointer=null;
document.querySelectorAll('[data-zoom]').forEach(button=>{
  button.addEventListener('pointerdown',event=>{
    if(!ready || !liveEnabled || held || zoomPointer!==null) return;
    event.preventDefault(); button.focus();
    zoomPointer=event.pointerId;
    button.setPointerCapture(event.pointerId);
    start({action:'zoom',direction:Number(button.dataset.zoom)},button);
  });
  const release=event=>{
    if(event.pointerId!==zoomPointer) return;
    zoomPointer=null; stop();
  };
  ['pointerup','pointercancel','lostpointercapture'].forEach(name=>button.addEventListener(name,release));
  button.addEventListener('keydown',event=>{
    if((event.code==='Space' || event.code==='Enter') && !event.repeat) {
      event.preventDefault(); start({action:'zoom',direction:Number(button.dataset.zoom)},button);
    }
  });
  button.addEventListener('keyup',event=>{
    if(event.code==='Space' || event.code==='Enter') {event.preventDefault(); stop();}
  });
  button.addEventListener('contextmenu',event=>event.preventDefault());
});
document.addEventListener('pointerup',()=>{if(held?.action==='zoom') stop();},true);
document.addEventListener('pointercancel',()=>{if(held?.action==='zoom') stop();},true);
$('speed').oninput = () => { $('speed-value').value = speed(); };
$('zoom-speed').oninput = () => { $('zoom-speed-value').value = zoomSpeed(); };
$('stop').onclick = () => {joystickPointer=null; zoomPointer=null; heldKey=null; return stop();};
const joystick = $('joystick');
let joystickPointer = null;
function positionStick(event) {
  const bounds = joystick.getBoundingClientRect();
  const radius = bounds.width / 2 - 43;
  let x = (event.clientX - bounds.left - bounds.width/2) / radius;
  let y = (event.clientY - bounds.top - bounds.height/2) / radius;
  const distance = Math.hypot(x,y);
  if(distance>1) {x/=distance; y/=distance;}
  $('stick').style.transform = `translate(${x*radius}px, ${y*radius}px)`;
  if(distance < .16) {
    if(held) stop();
    return;
  }
  const data = {action:'move',x:Math.abs(x)<.2?0:Math.sign(x),y:Math.abs(y)<.2?0:Math.sign(y),distance:Math.min(1,distance)};
  if(held) held=data;
  else start(data);
}
joystick.addEventListener('pointerdown', event => {
  if(!ready || !liveEnabled || joystickPointer!==null || held) return;
  event.preventDefault(); joystick.focus(); joystickPointer=event.pointerId;
  joystick.setPointerCapture(event.pointerId); positionStick(event);
});
joystick.addEventListener('pointermove', event => {
  if(event.pointerId!==joystickPointer) return;
  if(event.pointerType==='mouse' && event.buttons===0) {releaseStick(event); return;}
  positionStick(event);
});
function releaseStick(event) {
  if(event && event.pointerId!==joystickPointer) return;
  joystickPointer=null; $('stick').style.transform='translate(0px, 0px)';
  stop();
}
['pointerup','pointercancel','lostpointercapture'].forEach(name=>joystick.addEventListener(name, event=>{if(joystickPointer!==null) releaseStick(event);}));
joystick.addEventListener('contextmenu',event=>event.preventDefault());
// Capture release anywhere, including outside the control or browser content area.
window.addEventListener('pointerup',event=>{if(event.pointerId===joystickPointer) releaseStick(event);},true);
window.addEventListener('pointercancel',event=>{if(event.pointerId===joystickPointer) releaseStick(event);},true);
window.addEventListener('blur',()=>{if(joystickPointer!==null) releaseStick();});
function presetLabel(i) {return presetNames[String(presetLayout[activeSet][i])] || `Preset ${i+1}`;}
function renderPresets() {
  $('presets').replaceChildren();
  const profile=activeSet;
  const set=presetSets[profile];
  $('preset-set').value=profile;
  const slots=presetLayout[profile];
  const remaining=16-Object.values(presetLayout).reduce((n,list)=>n+list.length,0);
  $('add-preset').disabled=!ready || remaining===0;
  $('preset-capacity').textContent=remaining?`${remaining} more camera slots available across both sets`:'All 16 camera slots are assigned';
  $('preset-set-hint').textContent=`${set.name} · camera slots ${slots.map(slot=>slot+1).join(', ')}`;
  for(let i=0;i<slots.length;i++) {
    const card=document.createElement('div'); card.className='preset-card';
    const button=document.createElement('button'); button.className='preset-recall';
    button.disabled=!liveEnabled; button.textContent=presetLabel(i); button.title=`${set.name} · camera slot ${slots[i]+1}`;
    button.onclick=async()=>{
      const save=$('save-mode').checked;
      if(save && !confirm(`Save the current camera position to ${set.name} → “${presetLabel(i)}” (camera slot ${slots[i]+1})? This replaces that slot.`)) return;
      $('save-mode').checked=false; if(held) await stop(); await send({action:save?'save':'recall',preset:i,profile});
    };
    const rename=document.createElement('button'); rename.className='preset-rename'; rename.textContent='Rename';
    rename.setAttribute('aria-label',`Rename preset ${i+1}`);
    rename.onclick=async()=>{
      const name=prompt(`Name for ${set.name} preset ${i+1} (up to 40 characters):`,presetLabel(i));
      if(name===null) return;
      try {
        await post('/api/preset-name',{preset:i,name,profile});
        presetNames[String(slots[i])]=name.trim(); renderPresets();
      } catch(error) {status(error.message);}
    };
    card.append(button,rename); $('presets').append(card);
  }
}
$('add-preset').onclick=async()=>{
  if(!ready) return;
  $('add-preset').disabled=true;
  try {
    const result=await post('/api/preset-add',{profile:activeSet});
    presetLayout=result.preset_layout; renderPresets();
  } catch(error) {status(error.message); renderPresets();}
};
$('preset-set').onchange=()=>{
  activeSet=$('preset-set').value; $('save-mode').checked=false;
  try {localStorage.setItem('ptz-preset-set',activeSet);} catch(_) {}
  renderPresets();
  status(`${presetSets[activeSet].name} selected — camera has not moved`);
};
renderPresets();
const keys = {ArrowUp:{action:'move',x:0,y:-1},ArrowDown:{action:'move',x:0,y:1},ArrowLeft:{action:'move',x:-1,y:0},ArrowRight:{action:'move',x:1,y:0},'+':{action:'zoom',direction:1},'=':{action:'zoom',direction:1},'-':{action:'zoom',direction:-1}};
let heldKey = null;
document.addEventListener('keydown', event => {
  if(/INPUT|SELECT|TEXTAREA|BUTTON/.test(event.target.tagName)) return;
  if(event.code==='Space') {event.preventDefault(); stop(); return;}
  if(keys[event.key]) {event.preventDefault(); if(!event.repeat && !held) {heldKey=event.key; start(keys[event.key]);}}
});
document.addEventListener('keyup', event => {if(event.key===heldKey) {heldKey=null; stop();}});
window.addEventListener('blur', () => {if(held) stop();});
document.addEventListener('visibilitychange', () => {if(document.hidden && held) stop();});
window.addEventListener('pagehide', () => {if(ready && liveEnabled) fetch(apiUrl('/api/command'),{method:'POST',headers:{'Content-Type':'application/json','X-PTZ-Token':token},body:JSON.stringify({action:'stop',client:clientId,order:++commandOrder}),keepalive:true}).catch(()=>{});});
function showMode(config, connectionStatus, live) {
  liveEnabled=Boolean(live);
  $('live-toggle').checked=liveEnabled;
  document.querySelectorAll('[data-zoom], .preset-recall').forEach(button=>button.disabled=!liveEnabled);
  $('joystick').setAttribute('aria-disabled',String(!liveEnabled));
  $('live-description').textContent=liveEnabled?'ON · camera commands enabled':'OFF · camera commands blocked';
  $('badge').textContent=liveEnabled?'LIVE CONTROL ON':'LIVE CONTROL OFF';
  $('badge').dataset.state=liveEnabled?'responding':'unverified';
  $('connection-label').textContent=config.mode==='demo'?'Demo':config.host;
  updateCameraAdmin(config);
  for(const name of ['mode','host','port']) $(name).disabled=liveEnabled;
  if(!liveEnabled) {held=null; clearInterval(timer); $('stick').style.transform='translate(0px,0px)';}
}
$('settings').onsubmit=event=>event.preventDefault();
$('live-toggle').onchange=async()=>{
  const enabled=$('live-toggle').checked;
  $('live-toggle').disabled=true;
  $('live-description').textContent=enabled?'Enabling camera commands…':'Stopping and disabling…';
  try {
    if(enabled) {
      const config={mode:$('mode').value,host:$('host').value.trim(),port:Number($('port').value),framing:'sony'};
      await post('/api/config',config);
    }
    held=null; clearInterval(timer);
    const result=await post('/api/live',{enabled});
    showMode({mode:$('mode').value,host:$('host').value},result.connection_status,result.live);
  } catch(error) {
    // Re-read authoritative state, including failures while stopping.
    try {await refreshState();} catch(_) {}
    status(error.message);
  } finally {$('live-toggle').disabled=false;}
};
async function refreshState() {
  const response=await fetch(apiUrl('/api/state'));
  if(!response.ok) throw new Error('Cannot reach controller bridge');
  const data=await response.json();
  token=data.token || token;
  if(JSON.stringify(presetLayout)!==JSON.stringify(data.preset_layout || presetLayout) || JSON.stringify(presetNames)!==JSON.stringify(data.preset_names || {})) {
    presetLayout=data.preset_layout || presetLayout; presetNames=data.preset_names || {}; renderPresets();
  }
  showPresetSpeed(data);
  showIPadAddress(data);
  showMode(data.config,data.connection_status,data.live);
  return data;
}
function connectBridge() {
  ready=false; liveEnabled=false; held=null; clearInterval(timer);
  $('badge').textContent='CONNECTING…';
  return fetch(apiUrl('/api/state')).then(response=>{
    if(!response.ok) throw new Error('HTTP '+response.status);
    return response.json();
  }).then(data=>{
    token=data.token; ready=true;
    for(const name of ['mode','host','port']) $(name).value=data.config[name];
    presetNames=data.preset_names || {}; presetLayout=data.preset_layout || presetLayout; renderPresets();
    showPresetSpeed(data);
    showIPadAddress(data);
    showMode(data.config,data.connection_status,data.live); status(data.event);
  }).catch(()=>{
    ready=false; liveEnabled=false;
    $('badge').textContent='NOT CONNECTED';
    $('badge').dataset.state='unverified';
    status(apiBase?'Cannot reach bridge server at '+apiBase+'. Check that PTZ Local and your tunnel are running.':'Enter your church bridge server URL in Connection and click Connect (or start PTZ Local on this device).');
  });
}
if($('bridge-connect')) {
  $('bridge-connect').onclick=()=>{
    const raw=$('bridge-url').value.trim();
    const normalized=normalizeBridge(raw);
    if(raw && !normalized) {status('Enter a valid http:// or https:// bridge server URL'); return;}
    apiBase=normalized;
    try {
      if(apiBase) localStorage.setItem('ptz-bridge-url',apiBase);
      else localStorage.removeItem('ptz-bridge-url');
    } catch(_) {}
    connectBridge();
  };
}
// Live control is shared by Mac and iPad. The server also rejects commands while off.
setInterval(()=>{if(ready && !$('live-toggle').disabled) refreshState().catch(()=>{liveEnabled=false; held=null; clearInterval(timer); $('badge').textContent='SERVICE UNAVAILABLE';});},2000);
connectBridge();

function showIPadAddress(data) {
  const section=$('ipad-access');
  const target=$('ipad-address');
  if(!target) return;
  const urls=data.ipad_urls || [];
  // Only show local LAN links when served directly from the Mac/local server.
  const isLocalOrigin=!apiBase && /^(localhost|127\.0\.0\.1|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(location.hostname);
  if(section) section.hidden=!isLocalOrigin || !urls.length;
  target.replaceChildren();
  if(!urls.length) {target.textContent='No local network address found. Connect this Mac to Wi-Fi and reopen PTZ Local.'; return;}
  for(const url of urls) {
    const link=document.createElement('a'); link.href=url; link.textContent=url;
    target.appendChild(link);
  }
}

let cameraAdminURL = '';
function updateCameraAdmin(config) {
  const button=$('camera-admin');
  if(!button) return;
  const parts=String(config.host || '').split('.');
  const valid=parts.length===4 && parts.every(part=>/^\d{1,3}$/.test(part) && Number(part)<=255);
  cameraAdminURL=config.mode==='visca-udp' && valid ? 'http://'+config.host+'/' : '';
  button.disabled=!cameraAdminURL;
}
$('camera-admin').onclick=async()=>{
  if(!cameraAdminURL || !confirm('Turn Live control OFF and open the camera admin page? To reboot, sign in there and choose Setting → System → Initialize → Reboot.')) return;
  // Open during the tap so iPad Safari does not block the new tab after awaiting.
  const target=window.open('about:blank','_blank');
  if(target) target.opener=null;
  const url=cameraAdminURL;
  const button=$('camera-admin'); button.disabled=true;
  held=null; clearInterval(timer); $('stick').style.transform='translate(0px,0px)';
  try {
    await post('/api/live',{enabled:false});
    await refreshState();
    $('camera-admin-status').textContent='Live control is OFF. In the camera page, sign in and choose Setting → System → Initialize → Reboot. Re-enable Live after the camera returns.';
    if(target) target.location.replace(url);
    else {
      const link=document.createElement('a'); link.href=url; link.target='_blank'; link.rel='noopener'; link.textContent='Open camera admin page';
      $('camera-admin-status').appendChild(document.createTextNode(' Safari blocked the tab: '));
      $('camera-admin-status').appendChild(link);
    }
  } catch(error) {
    if(target) target.close();
    $('camera-admin-status').textContent='Could not disable Live control: '+error.message;
  } finally {button.disabled=!cameraAdminURL;}
};

let slowPresetSupported=false;
let presetSpeedEditing=false;
$('preset-speed').value=2;
$('preset-speed-value').value=2;
$('preset-speed').oninput=()=>{
  presetSpeedEditing=true;
  $('preset-speed-value').value=$('preset-speed').value;
};
$('preset-speed').onchange=()=>{
  status('Preset transition speed '+$('preset-speed').value+' / 24 selected');
};
function showPresetSpeed(data) {
  slowPresetSupported=data.preset_recall_transport==='http-speed';
  if(!presetSpeedEditing && Number.isInteger(data.preset_speed)) {
    $('preset-speed').value=data.preset_speed;
    $('preset-speed-value').value=data.preset_speed;
  }
}
