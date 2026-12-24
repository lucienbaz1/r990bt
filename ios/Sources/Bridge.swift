/// Donne à la page le même `navigator.bluetooth` qu'un navigateur, appuyé sur CoreBluetooth.
let bridgeJS = #"""
(() => {
  "use strict";
  const call = async (op, args) => {
    try { return await webkit.messageHandlers.r990.postMessage({op, ...args}); }
    catch (e) { const t = String(e && e.message || e), i = t.indexOf("|"); throw i > 0 ? new DOMException(t.slice(i + 1), t.slice(0, i)) : new Error(t); }
  };
  const b64 = b => { let s = ""; for (const x of b) s += String.fromCharCode(x); return btoa(s); };
  const listeners = () => { const m = {}; return {
    addEventListener(t, f) { (m[t] ??= new Set()).add(f); }, removeEventListener(t, f) { m[t]?.delete(f); },
    fire(t) { for (const f of [...(m[t] || [])]) f({type: t, target: this}); } }; };
  const write = v => call("write", {data: b64(new Uint8Array(v.buffer || v, v.byteOffset || 0, v.byteLength))});
  const notify = {...listeners(), value: null, async startNotifications() { return notify; }};
  const writer = {properties: {write: true}, writeValueWithResponse: write, writeValueWithoutResponse: write, writeValue: write};
  const service = {async getCharacteristic(u) { return u.startsWith("48090001") ? notify : writer; }};
  const device = {...listeners(), id: "", name: "", gatt: {connected: false,
    async connect() { await call("connect"); device.gatt.connected = true; return {async getPrimaryService() { return service; }}; },
    disconnect() { const was = device.gatt.connected; device.gatt.connected = false; call("disconnect").catch(() => {}); if (was) device.fire("gattserverdisconnected"); }}};
  const use = d => Object.assign(device, {id: d.id, name: d.name});
  Object.defineProperty(navigator, "bluetooth", {configurable: true, value: {
    async getDevices() { const d = await call("known"); return d ? [use(d)] : []; },
    async requestDevice() { return use(await call("scan")); }}});
  Object.defineProperty(navigator, "vibrate", {configurable: true, value: () => { call("tick").catch(() => {}); return true; }});
  window.__r990 = {call, emit(kind, v) {
    if (kind === "drop") { if (device.gatt.connected) { device.gatt.connected = false; device.fire("gattserverdisconnected"); } return; }
    notify.value = new DataView(Uint8Array.from(atob(v), c => c.charCodeAt(0)).buffer); notify.fire("characteristicvaluechanged");
  }};
  try { if (window.__saved) localStorage.setItem("r990", window.__saved); } catch {}
  delete window.__saved;
})();
"""#
