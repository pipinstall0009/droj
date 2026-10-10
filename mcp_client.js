#!/usr/bin/env node

const { spawn } = require('child_process');
const proc = spawn('node', [
  'D:\\vs\\vedmak90\\addons\\godot-mcp-3.1.0\\build\\index.js'
], {
  stdio: ['pipe', 'pipe', 'pipe'],
  env: {
    ...process.env,
    GODOT_PATH: 'D:\\Godot\\Godot_v4.7.2-stable_mono_win64\\Godot_v4.7.2-stable_mono_win64.exe'
  }
});

proc.stderr.on('data', (d) => process.stderr.write(d));

let readBuf = '';
let pendingCallbacks = new Map();
let nextId = 100;

proc.stdout.on('data', (d) => {
  const text = d.toString();
  readBuf += text;
  const lines = readBuf.split('\n');
  readBuf = lines[lines.length - 1];
  for (let i = 0; i < lines.length - 1; i++) {
    const line = lines[i].trim();
    if (!line) continue;
    try {
      const msg = JSON.parse(line);
      if (msg.id !== undefined && pendingCallbacks.has(msg.id)) {
        const cb = pendingCallbacks.get(msg.id);
        pendingCallbacks.delete(msg.id);
        cb(msg);
      }
    } catch (e) {}
  }
});

function send(id, method, params) {
  return new Promise((resolve, reject) => {
    pendingCallbacks.set(id, resolve);
    const msg = JSON.stringify({ jsonrpc: '2.0', id: id, method: method, params: params || {} });
    proc.stdin.write(msg + '\n');
    setTimeout(() => {
      if (pendingCallbacks.has(id)) { pendingCallbacks.delete(id); reject(new Error('Timeout id=' + id)); }
    }, 15000);
  });
}

function callMethod(method, params) { return send(nextId++, method, params); }
function callTool(toolName, args) { return callMethod('tools/call', { name: toolName, arguments: args || {} }); }

function parseToolResult(resp) {
  if (resp.result?.content?.[0]?.text) {
    try { return JSON.parse(resp.result.content[0].text); } catch { return resp.result.content[0].text; }
  }
  return resp.result;
}

async function main() {
  console.error('=== MCP Godot Client ===');
  await new Promise(r => setTimeout(r, 2000));
  
  await send(1, 'initialize', { protocolVersion: '2024-11-05', capabilities: {}, clientInfo: { name: 'vedmak', version: '1.0' } });
  console.log('✓ Initialized');
  
  const toolsResp = await callMethod('tools/list');
  console.log('✓ Tools:', toolsResp.result.tools.length);
  
  // Project info
  const proj = parseToolResult(await callTool('get_project_info', { projectPath: '.' }));
  console.log('\n=== PROJECT ===');
  console.log('Name:', proj.name);
  console.log('Godot:', proj.godotVersion);
  console.log('Files:', JSON.stringify(proj.structure));
  
  // GD scripts
  const filesData = parseToolResult(await callTool('list_project_files', { projectPath: '.', extension: '.gd' }));
  const scripts = filesData.files || filesData;
  console.log('\n=== GD SCRIPTS (' + scripts.length + ') ===');
  for (const f of scripts) console.log('  ' + f);
  
  // Scene
  const scene = parseToolResult(await callTool('read_scene', { scenePath: 'scenes/world.tscn' }));
  console.log('\n=== SCENE: world.tscn ===');
  console.log('Nodes:', scene.nodes.length);
  for (const n of scene.nodes) {
    console.log('  ' + n.name + ' (' + n.type + ')' + (n.script ? ' [' + n.script + ']' : ''));
  }
  
  // Settings
  const settings = parseToolResult(await callTool('read_project_settings', { projectPath: '.' }));
  console.log('\n=== SETTINGS ===');
  console.log('Sections:', Object.keys(settings).join(', '));
  if (settings.autoload) console.log('Autoloads:', JSON.stringify(settings.autoload));
  
  // Validate
  const validation = parseToolResult(await callTool('validate_scripts', { projectPath: '.' }));
  console.log('\n=== VALIDATION ===');
  console.log('Valid:', validation.valid);
  console.log('Files:', validation.files?.length || 0);
  if (validation.errors?.length) {
    console.log('Errors:', validation.errors.length);
    for (const e of validation.errors.slice(0, 10)) {
      console.log('  ' + e.file + ':' + e.line + ' - ' + e.message.substring(0, 100));
    }
  }
  
  proc.kill();
  process.exit(0);
}

main().catch(e => { console.error('ERROR:', e.message); proc.kill(); process.exit(1); });
