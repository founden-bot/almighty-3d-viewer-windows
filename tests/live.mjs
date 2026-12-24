// live.mjs <aumid> <out folder> <site or "">: the installed app opens real files on this machine, the way Explorer hands them
// over. Without a site it talks to tests/page.html here (the hand-over alone); with one, to the viewer itself.
import http from "node:http"; import fs from "node:fs"; import path from "node:path"; import { execFileSync } from "node:child_process";
const [aumid, out, site] = process.argv.slice(2);
fs.mkdirSync(out, { recursive: true });
const here = path.resolve("."), models = path.join(here, "models"), saved = path.join(here, "saved");
fs.mkdirSync(saved, { recursive: true });
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const ps = (script, ...args) => execFileSync("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script, ...args], { encoding: "utf8" }).trim();
let failed = 0;
const check = (name, ok, more = "") => { console.log(`${ok ? "PASS" : "FAIL"}  ${name}${more ? `  ${more}` : ""}`); if (!ok) failed++; };

if (!site) http.createServer((q, r) => { r.setHeader("content-type", "text/html"); r.end(fs.readFileSync("tests/page.html")); }).listen(8123, "127.0.0.1");

async function page() {
  for (let i = 0; i < 60; i++) {
    try {
      const list = await (await fetch("http://127.0.0.1:9333/json")).json();
      const target = list.find((t) => t.type === "page" && /\/open|unlimited|claim/.test(t.url));
      if (target) {
        const socket = new WebSocket(target.webSocketDebuggerUrl), open = new Map(); let id = 0;
        await new Promise((r, j) => { socket.onopen = r; socket.onerror = j; });
        socket.onmessage = (m) => { const d = JSON.parse(m.data); open.get(d.id)?.(d.result); };
        const send = (method, params = {}) => new Promise((r) => { open.set(++id, r); socket.send(JSON.stringify({ id, method, params })); });
        return { send, close: () => socket.close(), ask: async (expression) => (await send("Runtime.evaluate", { expression, returnByValue: true, awaitPromise: true })).result?.value };
      }
    } catch {}
    await wait(500);
  }
  // What is on this machine instead: its screen, the app's processes and how its browser was started.
  ps("tests/screen.ps1", path.join(here, out, "no-page.png"));
  console.log(execFileSync("powershell", ["-NoProfile", "-Command", "Get-CimInstance Win32_Process | Where-Object { $_.Name -match 'Almighty3D|msedgewebview2' -and $_.CommandLine -notmatch '--type=' } | ForEach-Object { $_.Name + ' | ' + $_.CommandLine }; (Get-Process Almighty3D -ErrorAction Ignore).MainWindowTitle; Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Level = 2; StartTime = (Get-Date).AddMinutes(-3) } -ErrorAction Ignore | Select-Object -First 4 | ForEach-Object { $_.ProviderName + ': ' + $_.Message }"], { encoding: "utf8" }));
  throw new Error("the app's page never showed");
}
const end = async () => { try { execFileSync("taskkill", ["/IM", "Almighty3D.exe", "/F", "/T"], { stdio: "ignore" }); } catch {} await wait(1500); };
const titleOf = () => execFileSync("powershell", ["-NoProfile", "-Command", "(Get-Process Almighty3D -ErrorAction Ignore | Where-Object MainWindowTitle | Select-Object -First 1).MainWindowTitle"], { encoding: "utf8" }).trim();

if (!site) {
  for (const [file, expects] of [["box/box.gltf", ["box.gltf", "box.bin", "textures/wood.png"]], ["crate.obj", ["crate.obj", "crate.mtl", "crate-colour.png"]], ["part.stl", ["part.stl"]]]) {
    console.log("open:", ps("tests/open.ps1", aumid, path.join(models, file)));
    const p = await page(); let got = null;
    for (let i = 0; i < 40 && !got; i++) { got = await p.ask("window.result"); if (!got) await wait(250); }
    const paths = got?.files.map((f) => f.path) ?? [];
    check(`${file}: the page gets the file and what belongs to it, nothing else`, JSON.stringify([...paths].sort()) === JSON.stringify([...expects].sort()), paths.join(", "));
    const size = fs.statSync(path.join(models, file)).size;
    check(`${file}: its bytes arrive whole`, got?.files[0]?.size === size, `${got?.files[0]?.size} of ${size}`);
    await wait(1500);
    check("the page's file is saved", fs.existsSync(path.join(saved, "made here.stl")) && fs.readFileSync(path.join(saved, "made here.stl"), "utf8") === "saved by the page");
    check("the window carries the file's name", titleOf().startsWith(path.basename(file)), titleOf());
    ps("tests/screen.ps1", path.join(here, out, `handover-${path.basename(file)}.png`));
    fs.rmSync(path.join(saved, "made here.stl"), { force: true });
    p.close(); await end();
  }
} else {
  const files = fs.readdirSync("live-models").filter((f) => fs.statSync(path.join("live-models", f)).isFile() && !/\.(mtl|bin|png|jpg)$/i.test(f));
  for (const file of files) {
    const started = Date.now();
    ps("tests/open.ps1", aumid, path.join(here, "live-models", file));
    const p = await page(); let state = null;
    for (let i = 0; i < 180; i++) { state = await p.ask("(() => { const m = document.querySelector('[data-app-state]'); return m ? m.getAttribute('data-app-state') : null; })()"); if (state === "ready" || state === "error") break; await wait(500); }
    check(`${file}: on the stage`, state === "ready", `${state} after ${((Date.now() - started) / 1000).toFixed(1)} s, title "${titleOf()}"`);
    await wait(4000);
    ps("tests/screen.ps1", path.join(here, out, `live-${file}.png`));
    p.close(); await end();
  }
  // Without internet: the app starts from what it kept.
  execFileSync("powershell", ["-NoProfile", "-Command", "New-NetFirewallRule -DisplayName cut -Direction Outbound -Action Block -RemoteAddress Internet | Out-Null"]);
  try {
    ps("tests/open.ps1", aumid, path.join(here, "live-models", files[0]));
    const p = await page(); let state = null;
    for (let i = 0; i < 90; i++) { state = await p.ask("document.querySelector('[data-app-state]')?.getAttribute('data-app-state')"); if (state === "ready" || state === "error") break; await wait(500); }
    check(`${files[0]}: opens without internet`, state === "ready", String(state));
    ps("tests/screen.ps1", path.join(here, out, "offline.png"));
    p.close();
  } catch (e) { check("opens without internet", false, String(e.message)); }
  finally { execFileSync("powershell", ["-NoProfile", "-Command", "Remove-NetFirewallRule -DisplayName cut"]); await end(); }
}
console.log(failed ? `${failed} failed` : "all passed");
process.exit(failed ? 1 : 0);
