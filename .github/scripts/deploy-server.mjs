// Run from a private staging directory on the SSH host.
import { execFileSync, spawn, spawnSync } from 'node:child_process';
import { closeSync, lstatSync, mkdirSync, openSync, readFileSync, readdirSync, renameSync, rmdirSync, rmSync } from 'node:fs';
import { get } from 'node:http';
import { createServer } from 'node:net';
import { join } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';

if (Number(process.versions.node.split('.')[0]) < 24) throw new Error('Node.js 24+ is required.');
const stage = import.meta.dirname;
const directory = readFileSync(join(stage, 'destination'), 'utf8');
if (!/^[a-zA-Z0-9_][a-zA-Z0-9._-]*$/.test(directory)) throw new Error('Invalid deployment directory.');
const live = join(process.cwd(), directory);
const incoming = join(stage, 'LudorkServer');
const previous = join(process.cwd(), '.' + directory + '.previous');
const lock = join(live, 'data', '.server.lock');
const project = '50FUCK';

function state(path) {
  return lstatSync(path, { throwIfNoEntry: false });
}

function projectConfig(root) {
  const config = JSON.parse(readFileSync(join(root, 'config/project.json'), 'utf8'));
  if (config.version !== 1 || config.project !== project) {
    throw new Error('Expected a dedicated 50FUCK server installation.');
  }
  const { gamePort, managementPort } = config;
  if (![gamePort, managementPort].every(port => Number.isInteger(port) && port > 0 && port <= 65535)
      || gamePort === managementPort) {
    throw new Error('Invalid server port configuration.');
  }
  return { gamePort, managementPort };
}

async function checkPort(port, setting) {
  await new Promise((resolve, reject) => {
    const probe = createServer(socket => socket.destroy());
    probe.once('error', error => reject(new Error(`${setting} cannot listen (${error.code}). Check the configured port.`)));
    probe.listen(port, '0.0.0.0', () => probe.close(resolve));
  });
}

function processInfo(pid) {
  if (!Number.isSafeInteger(pid) || pid < 2) throw new Error('Invalid process ID.');
  const result = spawnSync('ps', ['-ww', '-p', String(pid), '-o', 'ppid=', '-o', 'args='], { encoding: 'utf8' });
  if (result.status === 1 && !result.stdout.trim()) return;
  const match = result.stdout?.trim().match(/^(\d+)\s+(.*)$/);
  if (result.status !== 0 || !match) throw new Error('Could not inspect the server process.');
  return { parent: Number(match[1]), command: match[2].replace(/^(?:\S*\/)?node(?:js)?\s+/, '') };
}

// The data lock belongs to the backend child. Only signal its verified supervisor.
function supervisor() {
  const file = state(lock);
  if (!file) return;
  if (!file.isFile()) throw new Error('Invalid server lock.');
  const backend = processInfo(JSON.parse(readFileSync(lock, 'utf8')).pid);
  if (!backend) return;
  const parent = processInfo(backend.parent);
  if (backend.command !== join(live, 'backend/main.js') ||
      ![join(live, 'tools/start.mjs'), 'tools/start.mjs'].includes(parent?.command)) {
    throw new Error('The data directory is in use by an unrecognised process.');
  }
  return backend.parent;
}

async function stop(pid) {
  process.kill(pid, 'SIGTERM');
  for (let i = 0; i < 100; ++i) {
    if (!processInfo(pid) && !state(lock)) return;
    await sleep(200);
  }
  throw new Error('Shutdown timed out. Refusing to replace a running server.');
}

function request(port, path) {
  return new Promise((resolve, reject) => {
    const req = get({ hostname: '127.0.0.1', port, path }, res => {
      let body = '';
      res.setEncoding('utf8');
      res.on('data', chunk => { body += chunk; });
      res.on('error', reject);
      res.on('end', () => res.statusCode === 200 ? resolve(body) : reject(new Error('Unexpected HTTP status.')));
    });
    req.setTimeout(1000, () => req.destroy(new Error('Health check timed out.')));
    req.on('error', reject);
  });
}

async function start() {
  const { gamePort, managementPort } = projectConfig(live);
  const log = openSync(join(live, 'server.log'), 'a', 0o600);
  const child = spawn(process.execPath, [join(live, 'tools/start.mjs')], {
    cwd: live, detached: true, stdio: ['ignore', log, log],
  });
  closeSync(log);
  child.unref();
  let failure;
  child.once('error', error => { failure = error; });
  const deadline = Date.now() + 35000;
  let phase = 'game health check';
  while (Date.now() < deadline) {
    await sleep(300);
    if (failure || child.exitCode !== null || child.signalCode !== null) break;
    try {
      phase = 'game health check';
      const health = JSON.parse(await request(gamePort, '/api/v1/health'));
      if (health.service !== 'LudorkServer' || health.project !== project) continue;
      phase = 'management website check';
      await request(managementPort, '/');
      phase = 'management proxy check';
      const proxied = JSON.parse(await request(managementPort, '/api/v1/health'));
      if (proxied.project !== project || proxied.service !== 'LudorkServer') continue;
      phase = 'process ownership check';
      if (supervisor() === child.pid) return;
    } catch {
      // Both listeners must be ready before the deployment can be committed.
    }
  }
  const reason = failure?.code ?? child.signalCode ?? (child.exitCode === null ? 'timeout' : `exit ${child.exitCode}`);
  if (child.pid && child.exitCode === null && child.signalCode === null) await stop(child.pid);
  throw new Error(`Server failed during ${phase} (${reason}). Check the failed deployment log.`);
}

const existing = state(live);
let current;
if (existing && !existing.isDirectory()) throw new Error('The target must be a real directory.');
if (existing) {
  const data = state(join(live, 'data'));
  if (data && !data.isDirectory()) throw new Error('Refusing to deploy over a linked or invalid data directory.');
  if (readdirSync(live).some(name => name !== 'data')) current = projectConfig(live);
}
if (state(previous)) throw new Error('Another deployment or an unfinished rollback needs attention.');

execFileSync('tar', ['-xzf', join(stage, 'server.tar.gz'), '-C', stage]);
const next = projectConfig(incoming);
if (state(join(incoming, 'data'))) throw new Error('A server package must not contain data.');
for (const file of ['tools/start.mjs', 'backend/main.js', 'backend/management.js', 'frontend/index.html',
  'projects/' + Buffer.from(project).toString('hex') + '/Main.lua']) {
  if (!state(join(incoming, file))?.isFile()) throw new Error('Incomplete server package.');
}
execFileSync('npm', ['ci', '--omit=dev', '--no-audit', '--no-fund'], { cwd: incoming, stdio: 'inherit' });

if (!existing) mkdirSync(live, { mode: 0o700 });
mkdirSync(previous, { mode: 0o700 });
const installed = [];
let stopped = false;
let starting = false;
try {
  const pid = supervisor();
  const owned = pid && current ? [current.gamePort, current.managementPort] : [];
  if (!owned.includes(next.gamePort)) await checkPort(next.gamePort, 'LUDORK_SERVER_PORT');
  if (!owned.includes(next.managementPort)) await checkPort(next.managementPort, 'LUDORK_SERVER_MANAGEMENT_PORT');
  if (pid) {
    console.log('Stopping the previous server.');
    await stop(pid);
    stopped = true;
  }
  // Keep data at its original path. Renames also cover dotfiles and never follow symlinks.
  for (const name of readdirSync(live)) {
    if (name !== 'data') renameSync(join(live, name), join(previous, name));
  }
  for (const name of readdirSync(incoming)) {
    renameSync(join(incoming, name), join(live, name));
    installed.push(name);
  }
  starting = true;
  await start();
} catch (error) {
  if (starting) {
    if (supervisor()) throw new Error('New server still running. Previous files retained for recovery.');
    const log = join(live, 'server.log');
    if (state(log)) renameSync(log, join(process.cwd(), '.' + directory + '.failed.log'));
  }
  if (!stopped && !installed.length && !readdirSync(previous).length) {
    rmdirSync(previous);
    throw error;
  }
  console.error('Server deployment failed. Restoring the previous installation.');
  for (const name of installed) renameSync(join(live, name), join(incoming, name));
  for (const name of readdirSync(previous)) renameSync(join(previous, name), join(live, name));
  if (stopped) await start();
  rmdirSync(previous);
  throw error;
}
rmSync(previous, { recursive: true });
console.log('Server is running. Game and management health checks passed.');
