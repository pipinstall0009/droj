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
  
  // Validate scripts
  console.log('=== VALIDATING SCRIPTS ===');
  const v = parse(await callTool('validate_scripts', {projectPath: '.'}));
  console.log('Result:', JSON.stringify(v).substring(0, 500));
  
  // Read enemy.gd
  console.log('\n=== READING enemy.gd ===');
  const enemy = parse(await callTool('read_file', {projectPath: '.', filePath: 'scripts/enemy/enemy.gd'}));
  console.log('Length:', typeof enemy === 'string' ? enemy.length : 0);
  if (typeof enemy === 'string') console.log(enemy.substring(0, 500));
  
  // Read world_builder.gd
  console.log('\n=== READING world_builder.gd ===');
  const wb = parse(await callTool('read_file', {projectPath: '.', filePath: 'scripts/world/world_builder.gd'}));
  console.log('Length:', typeof wb === 'string' ? wb.length : 0);
  if (typeof wb === 'string') console.log(wb.substring(0, 500));
  
  proc.kill();
  process.exit(0);
}
main().catch(e => { console.error(e); proc.kill(); process.exit(1); });
