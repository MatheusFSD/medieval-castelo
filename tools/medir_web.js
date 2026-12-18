// Exporta o jogo para a web, mede o que o navegador baixaria e roda o jogo num Chrome sem janela
// para ler, do console, quanto tempo a cena leva para montar (em WebAssembly, não no PC).
//
//   node tools/medir_web.js            exporta, mede o tamanho e roda no Chrome
//   node tools/medir_web.js --so-tamanho
//
//   node tools/medir_web.js --saida=<pasta>            exporta para essa pasta (em vez da temporária)
//   node tools/medir_web.js --comparar=<A>,<B> --rodadas=6
//        não exporta: roda as duas exportações ALTERNADAS (A, B, A, B...) e mostra a mediana de cada
//        número. Alternar anula a deriva da máquina (calor, outros programas) entre uma e outra.
//
// Variáveis opcionais: GODOT (caminho do executável console), CHROME (caminho do chrome.exe).
// Os tempos vêm das linhas "[medida] ..." que scripts/main.gd imprime em builds web.
// O Chrome sem janela usa renderização por software: os TEMPOS DE CARREGAMENTO (CPU) valem,
// mas o FPS não. Chamadas de desenho e triângulos por frame são contagens do motor e valem.

const { spawnSync, spawn } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');
const zlib = require('zlib');

const projeto = path.resolve(__dirname, '..');
const godot = process.env.GODOT || path.join(os.homedir(), 'Desktop', 'Godot_v4.7.2-stable_win64_console.exe');
const chrome = process.env.CHROME || 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const arg = nome => (process.argv.find(a => a.startsWith('--' + nome + '=')) || '').split('=').slice(1).join('=');
let saida = arg('saida') || path.join(os.tmpdir(), 'cinza_e_aco_web');
const comparar = arg('comparar');
const soTamanho = process.argv.includes('--so-tamanho');
const rodadas = Number((process.argv.find(a => a.startsWith('--rodadas=')) || '--rodadas=1').split('=')[1]);

function mb(bytes) { return (bytes / 1048576).toFixed(2).padStart(6); }

function exportar() {
  fs.rmSync(saida, { recursive: true, force: true });
  fs.mkdirSync(saida, { recursive: true });
  spawnSync(godot, ['--headless', '--path', projeto, '--import'], { stdio: 'ignore' });
  const r = spawnSync(godot, ['--headless', '--path', projeto, '--export-release', 'Web', path.join(saida, 'index.html')],
    { encoding: 'utf8' });
  if (r.status !== 0 || !fs.existsSync(path.join(saida, 'index.pck'))) {
    console.error('Falha na exportação:\n' + r.stdout + r.stderr);
    process.exit(1);
  }
}

function tamanhos() {
  console.log('\nTamanho (MB)        bruto    gzip  brotli');
  let totalBrotli = 0;
  for (const nome of ['index.wasm', 'index.pck', 'index.js']) {
    const dados = fs.readFileSync(path.join(saida, nome));
    const gz = zlib.gzipSync(dados, { level: 9 }).length;
    const br = zlib.brotliCompressSync(dados, { params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 9 } }).length;
    totalBrotli += br;
    console.log(`  ${nome.padEnd(14)} ${mb(dados.length)} ${mb(gz)} ${mb(br)}`);
  }
  console.log(`  ${'TOTAL brotli'.padEnd(14)} ${' '.repeat(14)} ${mb(totalBrotli)}`);
}

const tipos = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png' };

function servir() {
  return new Promise(resolve => {
    const servidor = http.createServer((req, res) => {
      const arquivo = path.join(saida, decodeURIComponent(req.url.split('?')[0]).replace(/^\/+/, '') || 'index.html');
      if (!fs.existsSync(arquivo) || fs.statSync(arquivo).isDirectory()) { res.writeHead(404); res.end(); return; }
      res.writeHead(200, { 'Content-Type': tipos[path.extname(arquivo)] || 'application/octet-stream' });
      fs.createReadStream(arquivo).pipe(res);
    });
    servidor.listen(0, '127.0.0.1', () => resolve(servidor));
  });
}

async function rodarNoChrome() {
  const servidor = await servir();
  const url = `http://127.0.0.1:${servidor.address().port}/index.html`;
  const perfil = fs.mkdtempSync(path.join(os.tmpdir(), 'chrome_medida_'));
  const linhas = [];
  const inicio = Date.now();
  await new Promise(resolve => {
    const p = spawn(chrome, ['--headless=new', '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
      '--ignore-gpu-blocklist', '--enable-logging=stderr', '--v=0', '--window-size=640,360',
      '--user-data-dir=' + perfil, url], { stdio: ['ignore', 'ignore', 'pipe'] });
    let buffer = '';
    const matar = () => { try { spawnSync('taskkill', ['/PID', String(p.pid), '/T', '/F'], { stdio: 'ignore' }); } catch (e) {} };
    const limite = setTimeout(() => { matar(); resolve(); }, 180000);
    p.stderr.on('data', trecho => {
      buffer += trecho.toString();
      let i;
      while ((i = buffer.indexOf('\n')) >= 0) {
        const linha = buffer.slice(0, i); buffer = buffer.slice(i + 1);
        const m = linha.match(/"(\[medida\][^"]*)"/);
        if (m) {
          linhas.push(m[1]);
          if (m[1].includes('[medida] fim')) { clearTimeout(limite); matar(); resolve(); }
        }
      }
    });
    p.on('exit', () => { clearTimeout(limite); resolve(); });
  });
  servidor.close();
  await new Promise(r => setTimeout(r, 1500));
  try { fs.rmSync(perfil, { recursive: true, force: true }); } catch (e) { /* o Chrome ainda segura arquivos: fica no temp */ }
  return { linhas, segundos: ((Date.now() - inicio) / 1000).toFixed(1) };
}

// Números (primeiro inteiro) de cada linha [medida] que interessa, para comparar exportações.
function extrair(linhas) {
  const v = {};
  const pega = (rotulo, regex) => { const l = linhas.find(x => regex.test(x)); if (l) v[rotulo] = Number(l.match(regex)[1]); };
  pega('motor+pck até a cena (ms)', /motor_e_pck_ate_a_cena_ms=([0-9]+)/);
  pega('montar a cena (ms)', /montar_cena_ms=([0-9]+)/);
  pega('praça (ms)', /praca=([0-9]+)/);
  pega('terreno (ms)', /terreno=([0-9]+)[)]/);
  pega('chamadas de desenho/frame', /chamadas_de_desenho=([0-9]+)/);
  pega('triângulos/frame', /triangulos=([0-9]+)/);
  pega('famintos dormindo', /famintos_dormindo=([0-9]+)/);
  pega('tufos de grama desenhados', /tufos_desenhados=([0-9]+)/);
  pega('corpos divididos após o título (ms)', /corpos dos famintos divididos[^=]*= ([0-9]+) ms/);
  return v;
}
const mediana = a => { const o = [...a].sort((x, y) => x - y); const m = o.length >> 1; return o.length % 2 ? o[m] : (o[m - 1] + o[m]) / 2; };

async function compararExportacoes(pastas) {
  const resultados = pastas.map(() => []);
  for (let i = 1; i <= rodadas; i++) {
    for (let k = 0; k < pastas.length; k++) {
      saida = pastas[k];
      const { linhas } = await rodarNoChrome();
      resultados[k].push(extrair(linhas));
      console.log(`  rodada ${i}/${rodadas}  ${path.basename(pastas[k])}: ${JSON.stringify(resultados[k][i - 1])}`);
    }
  }
  console.log();
  console.log('Mediana (mín–máx) de ' + rodadas + ' rodadas alternadas:');
  const chaves = Object.keys(resultados[0][0] || {});
  console.log('  ' + ''.padEnd(40) + pastas.map(p => path.basename(p).padEnd(26)).join(''));
  for (const c of chaves) {
    const colunas = resultados.map(r => { const xs = r.map(o => o[c]).filter(x => x !== undefined);
      return xs.length ? `${mediana(xs)} (${Math.min(...xs)}–${Math.max(...xs)})`.padEnd(26) : '-'.padEnd(26); });
    console.log('  ' + c.padEnd(40) + colunas.join(''));
  }
}

(async () => {
  if (comparar) { await compararExportacoes(comparar.split(',').map(p => path.resolve(p))); return; }
  exportar();
  tamanhos();
  if (soTamanho) return;
  for (let i = 1; i <= rodadas; i++) {
    const { linhas, segundos } = await rodarNoChrome();
    console.log(`\nNo Chrome (WebAssembly), rodada ${i}/${rodadas} (${segundos} s no total):`);
    if (!linhas.some(l => l.includes('fim'))) console.log('  (!) o jogo não chegou ao fim da medição');
    for (const l of linhas) console.log('  ' + l.replace('[medida] ', ''));
  }
})();
