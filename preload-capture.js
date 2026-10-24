const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('capture', {
  send: (bands) => ipcRenderer.send('bands', bands),
  status: (s) => ipcRenderer.send('audio-status', s),
  level: (l) => ipcRenderer.send('audio-level', l),
  devices: (d) => ipcRenderer.send('audio-devices', d),
});
