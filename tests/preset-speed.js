const fields={'preset-speed':{value:99},'preset-speed-value':{value:99}};
const $=id=>fields[id];
let message='';
const status=text=>{message=text;};
function check(ok,name) {if(!ok) throw new Error(name); print('PASS: '+name);}
const source=readFile('static/app.js');
eval(source.slice(source.indexOf('let slowPresetSupported=false;'))+`
check(Number(fields['preset-speed'].value)===2,'website defaults to 2');
showPresetSpeed({preset_speed:2,preset_recall_transport:'http-speed'});
check(slowPresetSupported,'updated service identifies slow HTTP recall');
fields['preset-speed'].value=1; fields['preset-speed'].oninput(); fields['preset-speed'].onchange();
showPresetSpeed({preset_speed:2,preset_recall_transport:'http-speed'});
check(Number(fields['preset-speed'].value)===1,'polling cannot overwrite chosen speed');
check(message.includes('1 / 24'),'slider applies selection without settings request');
showPresetSpeed({preset_speed:null});
check(!slowPresetSupported,'older service cannot silently use fast presets');
`);
