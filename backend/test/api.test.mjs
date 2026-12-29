// Pruebas de aceptación de la especificación 001 sobre PostgreSQL embebido y un flujo de Power Automate falso.
import { test, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import * as jose from 'jose';
import { crearApi } from '../../supabase/functions/api/nucleo.js';
import { abrirBase } from '../base.mjs';

const NAT = 'Cámara Natural';
const ACE = 'Cámara Acelerada';
const ENV = {
  SESION_SECRETO: 'x'.repeat(40), ENTRA_TENANT_ID: 't', ENTRA_CLIENT_ID: 'c', POWER_AUTOMATE_URL: 'https://flujo.test/x',
  TEAMS_TECNICOS: 'tec@x', TEAMS_SUPERVISORES: 'sup@x', TEAMS_JEFES: 'jef@x', CLAVE_DISPOSITIVO: 'disp', CLAVE_TICK: 'tick',
};
let base, correos, fallar, api;

function levantar(env = {}, demo = true) {
  api = crearApi({
    jose, q: base.q, env: { ...ENV, ...env }, demo,
    fetch: async (url, o) => {
      assert.equal(url, 'https://flujo.test/x');
      if (fallar) return new Response('caído', { status: 503 });
      const m = JSON.parse(o.body);
      correos.push({ a: m.para.split(';'), asunto: m.asunto, html: m.html });
      return new Response(null, { status: 202 });
    },
  });
}
beforeEach(async () => { base = await abrirBase(); correos = []; fallar = false; levantar(); });
afterEach(() => base.cerrar());

async function llamar(metodo, ruta, cuerpo, cab = {}) {
  const r = await api.manejar(new Request(`http://localhost/api${ruta}`, {
    method: metodo, headers: { 'content-type': 'application/json', ...cab }, body: cuerpo && JSON.stringify(cuerpo),
  }));
  return { estado: r.status, ...(await r.json().then((d) => (Array.isArray(d) ? { lista: d } : d))) };
}
const sensor = (ruta, c) => llamar('POST', ruta, c, { 'x-clave-dispositivo': 'disp' });
const leer = (temperatura, humedad = 75, camara = NAT) => sensor('/lecturas', { camara, temperatura, humedad });
async function como(rol) {
  const { token } = await llamar('POST', '/sesion', { rol });
  return (metodo, ruta, cuerpo) => llamar(metodo, ruta, cuerpo, { authorization: `Bearer ${token}` });
}
const pasan = (min) => base.q(`update alarmas set nivel_en = nivel_en - $1 * interval '1 minute'`, [min]);

test('RF-01: los parámetros originales incluyen sus extremos', async () => {
  for (const [t, h, c] of [[28, 70, NAT], [32, 80, NAT], [38, 75, ACE], [42, 75, ACE]]) await leer(t, h, c);
  assert.equal((await base.q('select * from alarmas')).length, 0);
  await leer(32.1); await leer(37.9, 75, ACE);
  assert.deepEqual((await base.q('select camara, direccion, limite from alarmas order by id')), [
    { camara: NAT, direccion: 'arriba', limite: 32 }, { camara: ACE, direccion: 'abajo', limite: 38 }]);
});

test('RF-10/11: una sola alarma por variable, con dirección y valor extremo', async () => {
  await leer(33, 60); await leer(35, 55); await leer(34, 58);
  const a = await base.q('select variable, direccion, valor_inicial, valor_extremo from alarmas order by variable desc');
  assert.deepEqual(a, [
    { variable: 'temperatura', direccion: 'arriba', valor_inicial: 33, valor_extremo: 35 },
    { variable: 'humedad', direccion: 'abajo', valor_inicial: 60, valor_extremo: 55 }]);
  assert.match(correos[0].asunto, /POR ARRIBA/);
  assert.match(correos[1].asunto, /POR DEBAJO/);
});

test('RF-10: cruzar de un extremo al otro cierra una alarma y abre otra', async () => {
  await leer(33); await leer(27);
  assert.deepEqual((await base.q('select direccion, normalizada_en is null as activa from alarmas order by id')),
    [{ direccion: 'arriba', activa: false }, { direccion: 'abajo', activa: true }]);
});

test('RF-12: escala a los 10 y 20 minutos con los grupos correctos y se detiene en el nivel 3', async () => {
  await leer(35);
  await api.tick(); await pasan(9.9); await api.tick();
  assert.deepEqual(correos.map((c) => c.a), [['tec@x']]);
  await pasan(0.2); await api.tick(); await api.tick();
  assert.deepEqual(correos.at(-1).a, ['tec@x', 'sup@x']); assert.equal(correos.length, 2);
  await pasan(10); await api.tick();
  assert.deepEqual(correos.at(-1).a, ['tec@x', 'sup@x', 'jef@x']); assert.equal(correos.length, 3);
  await pasan(60); await api.tick();
  assert.equal(correos.length, 3);
});

test('RF-13: atender detiene el escalamiento y no se puede atender dos veces', async () => {
  await leer(35);
  const tec = await como('tecnico');
  assert.equal((await tec('POST', '/alarmas/1/atender')).estado, 200);
  assert.equal((await tec('POST', '/alarmas/1/atender')).estado, 409);
  await pasan(60); await api.tick();
  assert.equal(correos.length, 1);
});

test('RF-14/15: normalizar avisa, y cerrar exige observación y valor en rango', async () => {
  await leer(35);
  const tec = await como('tecnico');
  const obs = { observacion: 'Se ajustó el climatizador' };
  assert.equal((await tec('POST', '/alarmas/1/resolver', obs)).estado, 409);
  await leer(30);
  assert.match(correos.at(-1).asunto, /NORMALIZADO/);
  await pasan(60); await api.tick();
  assert.equal(correos.length, 2);
  assert.equal((await tec('POST', '/alarmas/1/resolver', { observacion: '  corta  ' })).estado, 400);
  const r = await tec('POST', '/alarmas/1/resolver', obs);
  assert.equal(r.estado, 200); assert.equal(r.observacion, obs.observacion); assert.match(r.resuelta_por, /tecnico@demo/);
  assert.equal((await tec('POST', '/alarmas/1/resolver', obs)).estado, 409);
});

test('RF-17: reintenta 5 veces y luego marca error', async () => {
  fallar = true; await leer(35);
  for (let i = 0; i < 6; i++) await api.tick();
  const [n] = await base.q('select estado, intentos from notificaciones');
  assert.deepEqual(n, { estado: 'error', intentos: 5 });
});

test('RF-17: un fallo pasajero se recupera', async () => {
  fallar = true; await leer(35); fallar = false; await api.tick();
  assert.equal(correos.length, 1);
  assert.equal((await base.q('select estado from notificaciones'))[0].estado, 'enviada');
});

test('RF-17: sin flujo configurado nunca dice enviada', async () => {
  levantar({ POWER_AUTOMATE_URL: '' }); await leer(35);
  assert.equal((await base.q('select estado from notificaciones'))[0].estado, 'no_enviada');
  assert.equal(correos.length, 0);
});

test('D-1: direcciones repetidas se advierten y no se duplican', async () => {
  levantar({ TEAMS_JEFES: 'TEC@x' });
  assert.match(api.avisosConfiguracion().join(), /Técnicos y Jefes tienen la misma dirección/);
  await leer(35); await pasan(10); await api.tick(); await pasan(10); await api.tick();
  assert.deepEqual(correos.at(-1).a, ['tec@x', 'sup@x']);
});

test('RF-18/34/35: la simulación usa el mismo flujo, separada, sin enviar y con un solo control', async () => {
  const tec = await como('tecnico'); const sup = await como('supervisor');
  const l = { camara: NAT, temperatura: 25, humedad: 75, instancia: 'A' };
  assert.equal((await tec('POST', '/lecturas', l)).estado, 200);
  assert.equal((await sup('POST', '/lecturas', { ...l, instancia: 'B' })).estado, 409);
  const e = await tec('GET', '/estado?origen=simulacion');
  assert.equal(e.alarmas.length, 1); assert.equal(e.alarmas[0].notificaciones[0].estado, 'no_enviada');
  assert.equal(e.control.nombre, 'Demo tecnico');
  assert.equal((await tec('GET', '/estado')).alarmas.length, 0);
  assert.equal(correos.length, 0);
  assert.equal((await (await como('lector'))('POST', '/lecturas', { ...l, instancia: 'A' })).estado, 403);
});

test('RF-45: las mediciones aleatorias cubren ambas cámaras, abren alarmas, se conservan y nunca pasan por reales', async () => {
  assert.equal((await (await como('lector'))('POST', '/mediciones-aleatorias')).estado, 403);
  const tec = await como('tecnico');
  for (let i = 0; i < 25; i++) assert.equal((await tec('POST', '/mediciones-aleatorias')).estado, 200);
  const l = await base.q('select * from lecturas');
  assert.equal(l.length, 50);
  assert.equal(l.filter((x) => x.camara === NAT).length, 25);
  assert.ok(l.every((x) => x.origen === 'simulacion' && x.conservar));
  assert.ok(l.every((x) => Math.abs(x.temperatura - (x.camara === NAT ? 30 : 40)) <= 3 && Math.abs(x.humedad - 75) <= 7.5));
  assert.ok((await base.q('select 1 from alarmas')).length > 0);
  assert.equal(correos.length, 0);
  await base.q("update lecturas set fecha = fecha - interval '30 days'");
  await tec('POST', '/lecturas', { camara: NAT, temperatura: 30, humedad: 75, instancia: 'A' });
  await base.q("update lecturas set fecha = fecha - interval '30 days' where not conservar");
  await api.tick();
  assert.equal((await base.q('select 1 from lecturas')).length, 50);
});

test('RF-20/21/22: la alarma señala la puerta y a quién estaba en la antesala', async () => {
  const sup = await como('supervisor');
  await sup('POST', '/personal', { nombre: 'Ana', credencial: 'H1', origen: 'sensor' });
  assert.equal((await sensor('/accesos', { credencial: 'H1', tipo: 'entrada' })).permitido, true);
  assert.equal((await sensor('/accesos', { credencial: 'ZZ', tipo: 'entrada' })).acceso.tipo, 'denegado');
  await sensor('/puertas', { camara: NAT, abierta: true });
  assert.equal((await sensor('/puertas', { camara: NAT, abierta: true })).evento, null);
  await leer(27); await leer(45, 75, ACE);
  const [n, a] = await base.q('select causa_probable, puerta_id from alarmas order by id');
  assert.match(n.causa_probable, /seguía abierta.*Ana/); assert.equal(n.puerta_id, 1);
  assert.match(a.causa_probable, /Sin apertura/); assert.equal(a.puerta_id, null);
  await sensor('/puertas', { camara: NAT, abierta: false });
  await sensor('/accesos', { credencial: 'H1', tipo: 'salida' });
  assert.equal((await sup('GET', '/estado')).presentes, '');
  assert.ok((await sup('GET', '/puertas')).lista[0].cerrada_en);
});

test('RF-02/03/04: cambiar parámetros exige rol y motivo, audita y no reinterpreta el pasado', async () => {
  await leer(33);
  const c = { temp_nominal: 32, temp_tol: 2, hum_nominal: 75, hum_tol: 5, motivo: 'Nuevo protocolo' };
  const ruta = `/parametros/${encodeURIComponent(NAT)}`;
  assert.equal((await (await como('tecnico'))('PUT', ruta, c)).estado, 403);
  const sup = await como('supervisor');
  assert.equal((await sup('PUT', ruta, { ...c, motivo: '' })).estado, 400);
  assert.equal((await sup('PUT', ruta, { ...c, temp_tol: 0 })).estado, 400);
  assert.equal((await sup('PUT', ruta, c)).temp_nominal, 32);
  const [au] = (await sup('GET', '/auditoria')).lista;
  assert.equal(au.anterior.temp_nominal, 30); assert.equal(au.nuevo.temp_nominal, 32); assert.equal(au.motivo, 'Nuevo protocolo');
  await leer(33);
  assert.deepEqual((await base.q('select estado, t_max from lecturas order by id')), [{ estado: 'Alerta', t_max: 32 }, { estado: 'Normal', t_max: 34 }]);
  await assert.rejects(base.q('delete from auditoria'), /no se puede/);
  await assert.rejects(base.q(`update auditoria set motivo = 'x'`), /no se puede/);
});

test('RNF-05: la tabla mediciones existente alimenta alarmas y nunca falla por el módulo', async () => {
  await base.q(`insert into mediciones (camara, temperatura, humedad) values ($1, 50.5, 70)`, [NAT]);
  assert.equal((await base.q('select * from alarmas')).length, 1);
  await base.q(`insert into mediciones (camara, temperatura, humedad) values ('Otra', 1, 1)`);
  assert.equal((await base.q('select * from mediciones')).length, 2);
  await base.q(`insert into mediciones (camara, temperatura, humedad, fecha) values ($1, 30, 75, (now() at time zone 'utc') - interval '1 day')`, [NAT]);
  assert.equal((await base.q('select * from alarmas where normalizada_en is null')).length, 1, 'una lectura atrasada no normaliza');
});

test('Seguridad: sin sesión no hay datos y la demo no entra en producción', async () => {
  assert.equal((await llamar('GET', '/estado')).estado, 401);
  assert.equal((await llamar('POST', '/tick', {})).estado, 401);
  assert.equal((await llamar('GET', '/usuarios', null, { 'x-clave-dispositivo': 'disp' })).estado, 403);
  const { token } = await llamar('POST', '/sesion', { rol: 'administrador' });
  levantar({}, false);
  assert.equal((await llamar('GET', '/estado', null, { authorization: `Bearer ${token}` })).estado, 401);
  assert.equal((await llamar('POST', '/sesion', { rol: 'administrador' })).estado, 401);
});

test('Consultas: filtros por cámara, fecha e id', async () => {
  await leer(30); await leer(40, 75, ACE);
  const t = await como('lector');
  assert.equal((await t('GET', '/lecturas')).lista.length, 2);
  assert.equal((await t('GET', `/lecturas?camara=${encodeURIComponent(ACE)}`)).lista.length, 1);
  assert.equal((await t('GET', '/lecturas?despues=1')).lista.length, 1);
  assert.equal((await t('GET', '/lecturas?hasta=2020-01-01')).lista.length, 0);
  assert.equal((await t('GET', '/alarmas')).lista.length, 0);
  assert.equal((await t('GET', '/lecturas?desde=basura')).estado, 400);
});
