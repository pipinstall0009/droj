#!/usr/bin/env node
const { spawn } = require('child_process');
const proc = spawn('node', ['D:\\vs\\vedmak90\\addons\\godot-mcp-3.1.0\\build\\index.js'], {
  stdio: ['pipe', 'pipe', 'pipe'],
  env: { ...process.env, GODOT_PATH: 'D:\\Godot\\Godot_v4.7.2-stable_mono_win64\\Godot_v4.7.2-stable_mono_win64.exe' }
});
proc.stderr.on('data', d => process.stderr.write(d));
let buf = '';
let pending = new Map();
let nid = 100;
proc.stdout.on('data', d => {
  buf += d.toString();
  const lines = buf.split('\n');
  buf = lines[lines.length - 1];
  for (let i = 0; i < lines.length - 1; i++) {
    const l = lines[i].trim();
    if (!l) continue;
    try {
      const m = JSON.parse(l);
      if (m.id !== undefined && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); }
    } catch(e) {}
  }
});
function send(id, method, params) {
  return new Promise((resolve, reject) => {
    pending.set(id, resolve);
    proc.stdin.write(JSON.stringify({jsonrpc:'2.0',id:id,method:method,params:params||{}}) + '\n');
    setTimeout(() => { if(pending.has(id)){pending.delete(id);reject(new Error('Timeout id='+id));} }, 30000);
  });
}
function callMethod(method, params) { return send(nid++, method, params); }
function callTool(name, args) { return callMethod('tools/call', {name:name, arguments:args||{}}); }
function parse(resp) {
  if (resp.result?.content?.[0]?.text) { try { return JSON.parse(resp.result.content[0].text); } catch { return resp.result.content[0].text; } }
  return resp.result;
}
async function main() {
  await new Promise(r => setTimeout(r, 2000));
  await send(1, 'initialize', {protocolVersion:'2024-11-05',capabilities:{},clientInfo:{name:'vedmak',version:'1.0'}});
  
  console.log('=== VALIDATING MODIFIED FILES ===\n');
  
  const files = [
    'scripts/bug_tracker.gd',
    'scripts/enemy/states/enemy_state_patrol.gd',
    'scripts/player/player_combat_controller.gd',
    'scripts/advanced_player_controller.gd',
    'scripts/world/world_builder.gd',
    'scripts/player_animation_controller.gd'
  ];
  
  let allValid = true;
  for (const f of files) {
    try {
      const vr = parse(await callTool('validate_script', {projectPath: '.', scriptPath: f}));
      const status = vr.valid ? '✓ OK' : '✗ ERRORS (' + vr.errorCount + ')';
      console.log(f + ':', status);
      if (!vr.valid && vr.errors) {
        allValid = false;
        for (const e of vr.errors) {
          console.log('  ' + e.message.substring(0, 120));
        }
      }
    } catch(e) {
      console.log(f + ': ERROR - ' + e.message);
      allValid = false;
    }
  }
  
  console.log('\n=== RESULT ===');
  console.log(allValid ? 'All modified files are VALID ✓' : 'Some files have ERRORS ✗');
  
  proc.kill();
  process.exit(allValid ? 0 : 1);
}
main().catch(e => { console.error(e); proc.kill(); process.exit(1); });
