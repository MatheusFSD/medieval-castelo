// Abre uma exportação web do jogo num Chrome sem janela (renderização por software), joga um pouco
// (Enter para passar o título, andar) e salva capturas de tela. Serve para VER a versão web: texto
// do HUD, grama, personagens. Não é medição de FPS.
//
//   node tools/captura_web.js --pasta=<exportação> --saida=<pasta dos PNG> [--rotulo=nome]
//
// A exportação vem de: godot --headless --path . --export-release Web <pasta>/index.html
// (ou de tools/medir_web.js --so-tamanho --saida=<pasta>).
// Variável opcional: CHROME (caminho do chrome.exe).

const { spawn, spawnSync } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');

const arg = nome => (process.argv.find(a => a.startsWith('--' + nome + '=')) || '').split('=').slice(1).join('=');
const pasta = path.resolve(arg('pasta') || '');
const saida = path.resolve(arg('saida') || '.');
const rotulo = arg('rotulo') || path.basename(pasta);
const chrome = process.env.CHROME || 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
if (!arg('pasta') || !fs.existsSync(path.join(pasta, 'index.html'))) {
  console.error('Uso: node tools/captura_web.js --pasta=<exportação com index.html> --saida=<pasta> [--rotulo=nome]');
  process.exit(1);
}
fs.mkdirSync(saida, { recursive: true });

const tipos = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png' };
const espera = ms => new Promise(r => setTimeout(r, ms));

function servir() {
  return new Promise(resolve => {
    const s = http.createServer((req, res) => {
      const arquivo = path.join(pasta, decodeURIComponent(req.url.split('?')[0]).replace(/^\/+/, '') || 'index.html');
      if (!fs.existsSync(arquivo) || fs.statSync(arquivo).isDirectory()) { res.writeHead(404); res.end(); return; }
      res.writeHead(200, { 'Content-Type': tipos[path.extname(arquivo)] || 'application/octet-stream' });
      fs.createReadStream(arquivo).pipe(res);
    });
    s.listen(0, '127.0.0.1', () => resolve(s));
  });
}

function portaLivre() {
  return new Promise(resolve => {
    const s = http.createServer().listen(0, '127.0.0.1', () => { const p = s.address().port; s.close(() => resolve(p)); });
  });
}

(async () => {
  const servidor = await servir();
  const url = `http://127.0.0.1:${servidor.address().port}/index.html`;
  const porta = await portaLivre();
  const perfil = fs.mkdtempSync(path.join(os.tmpdir(), 'chrome_captura_'));
  const logs = [];
  const console_todo = [];     // tudo que o jogo e o motor escrevem no console do navegador
  const p = spawn(chrome, ['--headless=new', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist',
    '--enable-logging=stderr', '--v=0', '--window-size=1280,720', '--remote-debugging-port=' + porta,
    '--user-data-dir=' + perfil, url], { stdio: ['ignore', 'ignore', 'pipe'] });
  let buffer = '';
  let fim = false;
  p.stderr.on('data', t => {
    buffer += t.toString();
    let i;
    while ((i = buffer.indexOf('\n')) >= 0) {
      const l = buffer.slice(0, i); buffer = buffer.slice(i + 1);
      if (l.includes('CONSOLE')) console_todo.push(l.slice(0, 400));
      const m = l.match(/"(\[medida\][^"]*)"/);
      if (m) { logs.push(m[1]); if (m[1].includes('[medida] fim')) fim = true; }
      else if (/ERROR|Uncaught|SCRIPT ERROR/i.test(l) && /CONSOLE|godot/i.test(l)) logs.push(l.slice(0, 220));
    }
  });
  const matar = () => { try { spawnSync('taskkill', ['/PID', String(p.pid), '/T', '/F'], { stdio: 'ignore' }); } catch (e) {} };

  try {
    // Espera o jogo montar a cena (a linha [medida] fim sai no frame 90)
    const limite = Date.now() + 120000;
    while (!fim && Date.now() < limite) await espera(500);
    if (!fim) console.log('(!) o jogo não chegou ao frame 90 em 2 minutos');

    const alvos = await (await fetch(`http://127.0.0.1:${porta}/json/list`)).json();
    const pagina = alvos.find(a => a.type === 'page');
    const ws = new WebSocket(pagina.webSocketDebuggerUrl);
    await new Promise(r => ws.addEventListener('open', r));
    let id = 0;
    const pendentes = new Map();
    ws.addEventListener('message', e => { const m = JSON.parse(e.data); if (m.id && pendentes.has(m.id)) { pendentes.get(m.id)(m); pendentes.delete(m.id); } });
    const cdp = (metodo, params = {}) => new Promise(r => { const n = ++id; pendentes.set(n, r); ws.send(JSON.stringify({ id: n, method: metodo, params })); });
    const tecla = async (key, code, vk, ms = 80) => {
      await cdp('Input.dispatchKeyEvent', { type: 'rawKeyDown', key, code, windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk });
      await espera(ms);
      await cdp('Input.dispatchKeyEvent', { type: 'keyUp', key, code, windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk });
    };
    const foto = async nome => {
      const r = await cdp('Page.captureScreenshot', { format: 'png' });
      const arquivo = path.join(saida, `${rotulo}_${nome}.png`);
      fs.writeFileSync(arquivo, Buffer.from(r.result.data, 'base64'));
      console.log('captura: ' + arquivo);
    };

    await cdp('Input.dispatchMouseEvent', { type: 'mousePressed', x: 640, y: 360, button: 'left', clickCount: 1 });
    await cdp('Input.dispatchMouseEvent', { type: 'mouseReleased', x: 640, y: 360, button: 'left', clickCount: 1 });
    await espera(4000);                 // a narração do título digita devagar no software GL
    await foto('1_titulo');
    for (let k = 0; k < 12; k++) { await tecla('Enter', 'Enter', 13, 1500); await espera(2500); }
    await espera(3000);
    await foto('2_jogo');
    await tecla('w', 'KeyW', 87, 2500);  // anda para o norte um pouco
    await espera(2500);
    await foto('3_andando');
    ws.close();
  } finally {
    matar();
    servidor.close();
    await espera(1500);
    try { fs.rmSync(perfil, { recursive: true, force: true }); } catch (e) { /* o Chrome ainda segura arquivos */ }
  }
  fs.writeFileSync(path.join(saida, rotulo + '_console.txt'), console_todo.join('\n'));
  if (logs.length) { console.log('console do jogo:'); logs.forEach(l => console.log('  ' + l)); }
})();
