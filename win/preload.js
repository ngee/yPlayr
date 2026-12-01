const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('ymusic', {
  info: ipcRenderer.sendSync('info'),
  load: name => ipcRenderer.sendSync('store:load', name),
  save: (name, text) => ipcRenderer.invoke('store:save', name, text),
  hasKey: () => ipcRenderer.invoke('key:has'),
  setKey: k => ipcRenderer.invoke('key:set', k),
  clearKey: () => ipcRenderer.invoke('key:clear'),
  yt: (path, params) => ipcRenderer.invoke('yt:get', path, params),
  json: (url, params) => ipcRenderer.invoke('http:json', url, params),
  setMode: (mode, height) => ipcRenderer.invoke('win:mode', mode, height),
  setPin: on => ipcRenderer.invoke('win:pin', on),
  setIcon: name => ipcRenderer.invoke('win:icon', name),
  exportFile: (name, text) => ipcRenderer.invoke('file:export', name, text),
  importFile: () => ipcRenderer.invoke('file:import'),
  setLabels: l => ipcRenderer.send('labels', l),
  playState: (playing, title) => ipcRenderer.send('player:state', playing, title),
  onCommand: fn => ipcRenderer.on('cmd', (_e, name) => fn(name)),
});
