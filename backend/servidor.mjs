// Servidor propio: sirve la aplicación compilada y la API.
//   node servidor.mjs          → producción en servidor propio (configurar backend/.env)
//   node servidor.mjs --demo   → demostración local, sin Microsoft y solo accesible desde este equipo
import { createServer } from 'node:http';
import { randomBytes } from 'node:crypto';
import { readFile, stat } from 'node:fs/promises';
import { extname, join, normalize, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import * as jose from 'jose';
import { crearApi } from '../supabase/functions/api/nucleo.js';
import { abrirBase } from './base.mjs';

const aqui = fileURLToPath(new URL('.', import.meta.url));
try { process.loadEnvFile(join(aqui, '.env')); } catch { /* .env es opcional */ }

const demo = process.argv.includes('--demo');
const env = { ...process.env };
if (demo) env.SESION_SECRETO ||= randomBytes(32).toString('hex');
const puerto = Number(env.PUERTO || 8080);
const host = demo ? '127.0.0.1' : (env.HOST || '127.0.0.1');
const web = join(aqui, '..', 'build', 'web');

const base = await abrirBase({ url: demo ? undefined : env.DATABASE_URL, carpeta: env.CARPETA_DATOS || join(aqui, '.datos') });

// La demostración arranca con las mediciones que la aplicación ya muestra públicamente (solo lectura).
if (demo) {
  const [{ n }] = await base.q('select count(*)::integer as n from public.mediciones');
  if (!n && env.SUPABASE_URL && env.SUPABASE_CLAVE_PUBLICA) {
    try {
      const r = await fetch(`${env.SUPABASE_URL}/rest/v1/mediciones_dashboard?select=*&order=fecha.asc`,
        { headers: { apikey: env.SUPABASE_CLAVE_PUBLICA }, signal: AbortSignal.timeout(10000) });
      const filas = r.ok ? await r.json() : [];
      for (const f of filas) {
        await base.q(`insert into public.mediciones (camara, temperatura, humedad, estado, fecha)
          values ($1, $2, $3, $4, $5)`, [f.camara, f.temperatura, f.humedad, f.estado, f.fecha]);
      }
      // Son del pasado: no deben quedar como alarmas vigentes en la demostración.
      await base.q('delete from public.alarmas');
      console.log(`Histórico importado: ${filas.length} mediciones`);
    } catch (e) { console.warn('Sin histórico (no hay conexión):', e.message); }
  }
}

const api = crearApi({ jose, q: base.q, env, demo });
const TIPOS = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.png': 'image/png', '.ico': 'image/x-icon', '.otf': 'font/otf', '.ttf': 'font/ttf', '.css': 'text/css',
};

const servidor = createServer(async (req, res) => {
  try {
    const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
    if (url.pathname === '/api' || url.pathname.startsWith('/api/')) {
      const partes = [];
      let tam = 0;
      for await (const p of req) {
        tam += p.length;
        if (tam > 1e6) { res.writeHead(413).end(); return; }
        partes.push(p);
      }
      const r = await api.manejar(new Request(url, {
        method: req.method, headers: Object.entries(req.headers).filter(([, v]) => typeof v === 'string'),
        body: partes.length && req.method !== 'GET' ? Buffer.concat(partes) : undefined,
      }));
      res.writeHead(r.status, Object.fromEntries(r.headers)).end(Buffer.from(await r.arrayBuffer()));
      return;
    }
    let ruta = normalize(join(web, decodeURIComponent(url.pathname)));
    if (ruta !== web && !ruta.startsWith(web + sep) ) { res.writeHead(403).end(); return; }
    if ((await stat(ruta).catch(() => null))?.isDirectory()) ruta = join(ruta, 'index.html');
    const datos = await readFile(ruta).catch(() => null);
    if (!datos) { res.writeHead(404).end('No encontrado'); return; }
    res.writeHead(200, { 'Content-Type': TIPOS[extname(ruta)] || 'application/octet-stream', 'Cache-Control': 'no-cache' }).end(datos);
  } catch (e) {
    console.error(e);
    if (!res.headersSent) res.writeHead(500);
    res.end();
  }
});

servidor.listen(puerto, host, () => {
  console.log(`Monitoreo de Estabilidad en http://localhost:${puerto}  (${base.tipo}${demo ? ', DEMOSTRACIÓN' : ''})`);
  for (const a of api.avisosConfiguracion()) console.log(`  Aviso: ${a}`);
});
const reloj = setInterval(() => api.tick().catch((e) => console.error('tick', e)), 5000);

for (const s of ['SIGINT', 'SIGTERM']) {
  process.on(s, async () => { clearInterval(reloj); servidor.close(); await base.cerrar(); process.exit(0); });
}
