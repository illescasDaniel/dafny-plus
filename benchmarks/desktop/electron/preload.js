// The functions of the program that the page can call.
const { contextBridge, ipcRenderer } = require("electron");

contextBridge.exposeInMainWorld("bench", {
  plan: () => ipcRenderer.invoke("plan"),
  now: i => ipcRenderer.invoke("now", i),
  data: size => ipcRenderer.invoke("data", size),
  upload: bytes => ipcRenderer.invoke("upload", bytes),
  total: order => ipcRenderer.invoke("total", order),
  ready: at => ipcRenderer.invoke("ready", at),
  done: results => ipcRenderer.invoke("done", results),
});
