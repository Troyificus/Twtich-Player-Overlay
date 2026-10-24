// Local web server: serves the overlay and settings pages, pushes live data over WebSocket.
// Pure Node so it can be tested without Electron:  node server.js --demo
'use strict';
const http = require('http');
const fs = require('fs');
const path = require('path');
const { WebSocketServer } = require('ws');

const DEFAULTS = {
  // layout
  anchor: 'bottom-left',      // bottom-left | bottom-right | top-left | top-right
  offsetX: 40,
  offsetY: 30,
  scale: 1,
  width: 480,
  // colours
  accent: '#ff9632',
  accent2: '#ffd27a',
  textColor: '#f3e2c8',
  mutedColor: '#c58a4c',
  panelColor: '#0d0805',
  panelOpacity: 0.7,
  borderWidth: 2,
  radius: 12,
  glow: 0.45,
  font: 'Bahnschrift',
  // content
  label: 'Now playing',
  idleText: 'Stream starting soon',
  showLabel: true,
  showArt: true,
  showArtist: true,
  showAlbum: true,
  splitDashTitles: true,
  hideWhenIdle: false,
  idleSeconds: 8,
  // audio: '' = everything playing on this PC, otherwise an input device id
  audioDevice: '',
  // bars
  barCount: 40,
  barStyle: 'segmented',      // segmented | solid
  barHeight: 46,
  sensitivity: 1,
  fallSpeed: 1.6,
};

const NUMERIC = {
  offsetX: [-2000, 4000], offsetY: [-2000, 4000], scale: [0.3, 3], width: [300, 1200],
  panelOpacity: [0, 1], borderWidth: [0, 10], radius: [0, 60], glow: [0, 1],
  idleSeconds: [0, 600], barCount: [8, 96], barHeight: [16, 200], sensitivity: [0.2, 4], fallSpeed: [0.2, 6],
};
const CHOICES = { anchor: ['bottom-left', 'bottom-right', 'top-left', 'top-right'], barStyle: ['segmented', 'solid'] };

function clean(input, base) {
  const out = { ...base };
  if (!input || typeof input !== 'object') return out;
  for (const k of Object.keys(DEFAULTS)) {
    if (!(k in input)) continue;
    const d = DEFAULTS[k], v = input[k];
    if (typeof d === 'boolean') out[k] = Boolean(v);
    else if (typeof d === 'number') {
      const n = Number(v);
      if (Number.isFinite(n)) { const [lo, hi] = NUMERIC[k] || [-1e9, 1e9]; out[k] = Math.min(hi, Math.max(lo, n)); }
    } else if (CHOICES[k]) { if (CHOICES[k].includes(v)) out[k] = v; }
    else if (/color|accent/i.test(k)) { if (/^#[0-9a-f]{6}$/i.test(String(v))) out[k] = String(v); }
    else out[k] = String(v).slice(0, 200);
  }
  return out;
}

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.svg': 'image/svg+xml', '.png': 'image/png', '.json': 'application/json' };

function createServer({ port = 8765, publicDir, settingsPath, overrideDir } = {}) {
  let settings = { ...DEFAULTS };
  try { if (settingsPath && fs.existsSync(settingsPath)) settings = clean(JSON.parse(fs.readFileSync(settingsPath, 'utf8')), DEFAULTS); } catch (_) {}

  let track = null;                 // last now-playing message
  let status = { audio: 'starting', media: 'starting' };

  function save() {
    if (!settingsPath) return;
    try { fs.mkdirSync(path.dirname(settingsPath), { recursive: true }); fs.writeFileSync(settingsPath, JSON.stringify(settings, null, 2)); } catch (_) {}
  }

  function readFile(name) {
    // a folder called "overlay" beside the exe can override the built in pages
    for (const dir of [overrideDir, publicDir]) {
      if (!dir) continue;
      const p = path.join(dir, name);
      if (p.startsWith(dir) && fs.existsSync(p) && fs.statSync(p).isFile()) return fs.readFileSync(p);
    }
    return null;
  }

  const server = http.createServer((req, res) => {
    const url = new URL(req.url, 'http://x');
    let name = url.pathname;
    if (name === '/') { res.writeHead(302, { Location: '/settings' }); return res.end(); }
    if (name === '/overlay') name = '/overlay.html';
    if (name === '/settings') name = '/settings.html';
    const body = readFile(path.normalize(name).replace(/^([/\\])+/, ''));
    if (!body) { res.writeHead(404); return res.end('Not found'); }
    res.writeHead(200, { 'Content-Type': MIME[path.extname(name)] || 'application/octet-stream', 'Cache-Control': 'no-store' });
    res.end(body);
  });

  const wss = new WebSocketServer({ server, path: '/ws' });
  const send = (ws, obj) => { if (ws.readyState === 1) ws.send(JSON.stringify(obj)); };
  const broadcast = (obj) => { const s = JSON.stringify(obj); for (const c of wss.clients) if (c.readyState === 1) c.send(s); };

  wss.on('connection', (ws) => {
    send(ws, { t: 'settings', s: settings, defaults: DEFAULTS });
    send(ws, { t: 'status', ...status });
    if (track) send(ws, { t: 'track', ...track });
    ws.on('message', (raw) => {
      let m; try { m = JSON.parse(raw); } catch (_) { return; }
      if (m.t === 'setSettings') { settings = clean(m.s, settings); save(); broadcast({ t: 'settings', s: settings }); }
      if (m.t === 'resetSettings') { settings = { ...DEFAULTS }; save(); broadcast({ t: 'settings', s: settings }); }
    });
  });

  return {
    listen() {
      return new Promise((resolve, reject) => {
        server.once('error', reject);
        server.listen(port, '127.0.0.1', () => resolve(port));
      });
    },
    close() { wss.close(); server.close(); },
    pushBands(bands) { const s = JSON.stringify({ t: 'b', d: bands }); for (const c of wss.clients) if (c.readyState === 1) c.send(s); },
    pushTrack(t) { track = t; broadcast({ t: 'track', ...t }); },
    setStatus(part) { status = { ...status, ...part }; broadcast({ t: 'status', ...status }); },
    get settings() { return settings; },
  };
}

module.exports = { createServer, DEFAULTS };

// ---------- demo mode for testing without Windows ----------
if (require.main === module && process.argv.includes('--demo')) {
  const srv = createServer({ port: 8765, publicDir: path.join(__dirname, 'public'), settingsPath: path.join(__dirname, '.demo-settings.json') });
  srv.listen().then(() => console.log('Demo server on http://127.0.0.1:8765/settings'));
  srv.setStatus({ audio: 'ok', media: 'ok', devices: [{ id: 'abc', label: 'Stereo Mix (Realtek Audio)' }, { id: 'def', label: 'CABLE Output (VB-Audio Virtual Cable)' }] });
  setInterval(() => srv.setStatus({ audioLevel: { level: 40 + Math.round(Math.random() * 30), state: 'running', source: srv.settings.audioDevice ? 'device' : 'pc' } }), 1000);
  const art = (c1, c2) => 'data:image/svg+xml;base64,' + Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="300" height="300"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${c1}"/><stop offset="1" stop-color="${c2}"/></linearGradient></defs><rect width="300" height="300" fill="url(#g)"/><circle cx="150" cy="150" r="70" fill="none" stroke="#000" stroke-opacity=".35" stroke-width="18"/></svg>`).toString('base64');
  const tracks = [
    { title: 'Rip and Tear', artist: 'Mick Gordon', album: 'DOOM (Original Game Soundtrack)', app: 'Spotify.exe', status: 'Playing', art: art('#7a1d0c', '#f2a03d') },
    { title: 'A really long song title that will not fit inside the panel at all', artist: 'Some Artist feat. Another Artist', album: '', app: 'chrome.exe', status: 'Playing', art: '' },
    { title: 'Paused track', artist: 'Quiet Band', album: 'Interlude', app: 'Spotify.exe', status: 'Paused', art: art('#203040', '#90b0d0') },
  ];
  let i = 0;
  const next = () => { srv.pushTrack(tracks[i % tracks.length]); i++; };
  next();
  if (!process.argv.includes('--static')) setInterval(next, 8000);
  const start = Date.now();
  setInterval(() => {
    const t = (Date.now() - start) / 1000, beat = Math.pow(Math.max(0, Math.sin(t * Math.PI * 2)), 6);
    const d = [];
    for (let b = 0; b < 64; b++) { const x = b / 64; d.push(Math.round(255 * Math.max(0, Math.min(1, 0.55 + 0.3 * Math.sin(t * 2.3 + x * 11) * Math.sin(t * 0.8 + x * 4) - x * 0.35 + (x < 0.15 ? beat * 0.35 : 0))))); }
    srv.pushBands(d);
  }, 16);
}
