'use strict';
const { app, BrowserWindow, session, desktopCapturer, ipcMain, dialog, shell } = require('electron');
const path = require('path');
const fs = require('fs');
const { spawn } = require('child_process');
const readline = require('readline');
const { createServer } = require('./server');

const PORT = Number(process.env.NOW_PLAYING_PORT) || 8765;

if (!app.requestSingleInstanceLock()) { app.quit(); }

let server, controlWin, captureWin, ps, quitting = false;

function startMediaWatcher() {
  // PowerShell needs a real file, so copy the script out of the app bundle
  const script = path.join(app.getPath('userData'), 'media.ps1');
  try { fs.writeFileSync(script, fs.readFileSync(path.join(__dirname, 'media.ps1'))); }
  catch (e) { server.setStatus({ media: 'could not write helper script: ' + e.message }); return; }

  ps = spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', script], { windowsHide: true });
  ps.on('error', (e) => server.setStatus({ media: 'PowerShell is not available: ' + e.message }));
  const rl = readline.createInterface({ input: ps.stdout });
  rl.on('line', (line) => {
    let m; try { m = JSON.parse(line.replace(/^﻿/, '')); } catch (_) { return; }
    if (m.type === 'ready') server.setStatus({ media: 'ok' });
    else if (m.type === 'error') server.setStatus({ media: m.message || 'unknown error' });
    // Song info still works and album art does not, so this is a note
    // alongside the song info rather than an error in place of it.
    else if (m.type === 'artwarn') server.setStatus({ artNote: m.message || 'unknown error' });
    else if (m.type === 'track') {
      server.setStatus({ media: 'ok' });
      server.pushTrack({ status: m.status, title: m.title || '', artist: m.artist || '', album: m.album || '', app: m.app || '', art: m.art || '' });
    }
  });
  ps.stderr.on('data', (d) => console.error('[media]', String(d)));
  ps.on('exit', () => { ps = null; if (!quitting) setTimeout(startMediaWatcher, 3000); });
}

function startCapture() {
  captureWin = new BrowserWindow({
    show: false,
    webPreferences: { preload: path.join(__dirname, 'preload-capture.js'), backgroundThrottling: false, autoplayPolicy: 'no-user-gesture-required' },
  });
  captureWin.loadFile(path.join(__dirname, 'capture.html'), { query: { port: String(PORT) } });
  captureWin.on('closed', () => { captureWin = null; if (!quitting) setTimeout(startCapture, 2000); });
}

app.whenReady().then(async () => {
  // Give the hidden capture window the whole system's audio (Windows loopback)
  session.defaultSession.setDisplayMediaRequestHandler((request, callback) => {
    desktopCapturer.getSources({ types: ['screen'] })
      .then((sources) => callback({ video: sources[0], audio: 'loopback' }))
      .catch(() => callback({}));
  });

  const overrideDir = path.join(path.dirname(process.execPath), 'overlay');
  server = createServer({
    port: PORT,
    publicDir: path.join(__dirname, 'public'),
    settingsPath: path.join(app.getPath('userData'), 'settings.json'),
    overrideDir: fs.existsSync(overrideDir) ? overrideDir : null,
  });
  try { await server.listen(); }
  catch (e) {
    dialog.showErrorBox('Now Playing Overlay',
      e.code === 'EADDRINUSE'
        ? `Port ${PORT} is already in use. The overlay may already be running.`
        : 'Could not start the local server: ' + e.message);
    app.quit(); return;
  }

  ipcMain.on('bands', (_e, b) => server.pushBands(b));
  ipcMain.on('audio-status', (_e, s) => server.setStatus({ audio: s }));
  ipcMain.on('audio-level', (_e, l) => server.setStatus({ audioLevel: l }));
  ipcMain.on('audio-devices', (_e, d) => server.setStatus({ devices: Array.isArray(d) ? d.slice(0, 50) : [] }));

  startCapture();
  if (process.platform === 'win32') startMediaWatcher();
  else server.setStatus({ media: 'song info is only available on Windows' });

  controlWin = new BrowserWindow({
    width: 940, height: 900, minWidth: 520, minHeight: 500,
    title: 'Now Playing Overlay', backgroundColor: '#14100d', autoHideMenuBar: true,
  });
  controlWin.loadURL(`http://127.0.0.1:${PORT}/settings`);
  controlWin.webContents.setWindowOpenHandler(({ url }) => { shell.openExternal(url); return { action: 'deny' }; });
  controlWin.on('closed', () => { controlWin = null; app.quit(); });
});

app.on('second-instance', () => { if (controlWin) { if (controlWin.isMinimized()) controlWin.restore(); controlWin.focus(); } });
app.on('before-quit', () => { quitting = true; if (ps) ps.kill(); if (server) server.close(); });
app.on('window-all-closed', () => app.quit());
