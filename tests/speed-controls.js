const source=readFile('static/app.js');
const pulse=source.slice(source.indexOf('async function pulse()'),source.indexOf('function start('));
const check=new Function('motion','panSpeed','zoomSetting',`
  let held=motion,busy=false;
  const speed=()=>panSpeed,zoomSpeed=()=>zoomSetting;
  let packet;
  const send=async data=>{packet=data;};
  ${pulse}
  return pulse().then(()=>packet);
`);
Promise.all([
  check({action:'move',distance:1},24,3),
  check({action:'move',distance:.5},24,3),
  check({action:'zoom',direction:1},24,0)
]).then(packets=>{
  if(packets[0].speed!==24 || packets[1].speed!==12 || packets[2].speed!==0) throw Error('Pan and zoom speed ranges must be independent');
  print('Full-speed movement, proportional joystick, and separate zero-speed zoom checks passed');
});
