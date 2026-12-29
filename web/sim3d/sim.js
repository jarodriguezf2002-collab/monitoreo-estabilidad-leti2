// Lógica del recorrido: jugador, interacción, clima y conexión en tiempo real con la aplicación.
import * as THREE from './vendor/three.module.js';
import { construirEscena } from './escena.js';
import { avanzar, MODOS, NOMBRE_MODO } from './fisica.js';
import { ACELERADA, DATALOGGERS, LECTOR, NATURAL, PULSADOR, SALAS, salaEn } from './plano.js';

const $ = (s) => document.querySelector(s);
const CAMARAS = [NATURAL, ACELERADA];
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

// ---------- Conexión ----------
// La aplicación Flutter deja aquí la dirección de la API y la sesión (mismo origen).
// Sigue el tema de la aplicación; el evento llega cuando se cambia en la ventana principal.
const aplicarTema = () => document.documentElement.classList.toggle('oscuro', localStorage.getItem('leti_tema') === 'oscuro');
aplicarTema();
addEventListener('storage', aplicarTema);

const conexion = () => { try { return JSON.parse(sessionStorage.getItem('leti_api') || 'null'); } catch { return null; } };
// Sobrevive a una recarga, para no quedar bloqueado por uno mismo.
const instancia = sessionStorage.getItem('leti_instancia') || Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, '0')).join('');
sessionStorage.setItem('leti_instancia', instancia);
async function api(metodo, ruta, cuerpo) {
  const c = conexion();
  if (!c?.token) throw Object.assign(new Error('Sin sesión'), { estado: 401 });
  const r = await fetch(c.url + ruta, {
    method: metodo, headers: { Authorization: `Bearer ${c.token}`, ...(cuerpo && { 'Content-Type': 'application/json' }) },
    body: cuerpo && JSON.stringify({ ...cuerpo, instancia }),
  });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw Object.assign(new Error(j.error || `Error ${r.status}`), { estado: r.status });
  return j;
}

// Los eventos salen en orden (una entrada debe llegar antes que la puerta que abre).
let cola = Promise.resolve();
let espectador = null; // motivo por el que esta ventana solo observa
let conectado = true;
function enviar(ruta, cuerpo) {
  const p = cola.then(() => api('POST', ruta, cuerpo)).then((r) => {
    espectador = null; conectado = true;
    window.parent.postMessage({ tipo: 'leti-evento', ruta }, location.origin);
    return r;
  });
  cola = p.catch((e) => {
    if (e.estado === 409 || e.estado === 403) espectador = e.message;
    else conectado = false;
  });
  return p;
}

// ---------- Estado, conservado si se recarga la página ----------
const inicial = {
  lecturas: { [NATURAL]: { temperatura: 30, humedad: 75 }, [ACELERADA]: { temperatura: 40, humedad: 75 } },
  modos: { [NATURAL]: 'normal', [ACELERADA]: 'normal' },
  abiertas: { natural: false, acelerada: false },
  persona: null, ritmo: 1, jugador: { x: 0.85, z: 7.6, yaw: 0, pitch: 0 },
};
let e = structuredClone(inicial);
try { e = { ...e, ...JSON.parse(sessionStorage.getItem('leti_sim') || '{}') }; } catch { /* estado dañado: se empieza de cero */ }
const parametros = {
  [NATURAL]: { temp_nominal: 30, temp_tol: 2, hum_nominal: 75, hum_tol: 5 },
  [ACELERADA]: { temp_nominal: 40, temp_tol: 2, hum_nominal: 75, hum_tol: 5 },
};
let servidor = null;
const fueraDe = (cam, l = e.lecturas[cam]) => {
  const p = parametros[cam];
  return { t: Math.abs(l.temperatura - p.temp_nominal) > p.temp_tol, h: Math.abs(l.humedad - p.hum_nominal) > p.hum_tol };
};

// ---------- Escena ----------
const lienzo = $('#escena');
const render = new THREE.WebGLRenderer({ canvas: lienzo, antialias: true });
render.setPixelRatio(Math.min(devicePixelRatio, 2));
render.toneMapping = THREE.NeutralToneMapping;
const camara = new THREE.PerspectiveCamera(68, 1, 0.03, 120);
camara.rotation.order = 'YXZ';
const mundo = construirEscena();
const { puertas } = mundo;
for (const id of ['natural', 'acelerada']) { puertas[id].abierta = e.abiertas[id]; puertas[id].avance = e.abiertas[id] ? 1 : 0; }
let enPlanta = false;
function ajustar() {
  const w = innerWidth; const h = innerHeight;
  if (!w || !h) return;
  render.setSize(w, h, false); camara.aspect = w / h; camara.updateProjectionMatrix();
}
addEventListener('resize', ajustar); ajustar();

// ---------- Bitácora ----------
const bitacora = [];
function anotar(txt) {
  bitacora.unshift([new Date().toLocaleTimeString('es-VE', { hour12: false }), txt]);
  bitacora.length = Math.min(bitacora.length, 5);
  $('#bitacora ol').innerHTML = bitacora.map(([h, t]) => `<li><time>${h}</time>${esc(t)}</li>`).join('');
}

// ---------- Acciones ----------
let cierreEntrada = 0;
function moverPuerta(id) {
  const p = puertas[id];
  p.abierta = !p.abierta; e.abiertas[id] = p.abierta;
  anotar(`Sensor magnético: ${p.camara} ${p.abierta ? 'abierta' : 'cerrada'}`);
  enviar('/puertas', { camara: p.camara, abierta: p.abierta }).catch(() => {});
}
function abrirEntrada() { puertas.entrada.abierta = true; cierreEntrada = performance.now() + 7000; }

const dialogo = $('#biometrico');
async function usarLector() {
  document.exitPointerLock?.();
  teclas.clear();
  const lista = dialogo.querySelector('.personas');
  const res = $('#resultado'); res.textContent = ''; res.className = '';
  lista.textContent = 'Consultando personal registrado…';
  dialogo.showModal();
  let personas = [];
  try { personas = await api('GET', '/personal?origen=simulacion'); } catch (er) { res.textContent = er.message; res.className = 'negado'; }
  lista.textContent = '';
  for (const p of [...personas.filter((x) => x.activo), { nombre: 'Persona no registrada', cargo: 'Probar acceso denegado', credencial: 'DESCONOCIDA' }]) {
    const b = document.createElement('button');
    b.innerHTML = `<b>${esc(p.nombre)}</b><br>${esc(p.cargo)}`;
    b.onclick = async () => {
      lista.querySelectorAll('button').forEach((x) => { x.disabled = true; });
      try {
        const r = await enviar('/accesos', { credencial: p.credencial, tipo: 'entrada' });
        mundo.bio.dibujar(r.permitido ? 'permitido' : 'negado');
        setTimeout(() => mundo.bio.dibujar(), 5000);
        res.textContent = r.permitido ? `Acceso permitido: ${p.nombre}` : 'Acceso denegado: huella no reconocida';
        res.className = r.permitido ? '' : 'negado';
        anotar(r.permitido ? `Biométrico: entró ${p.nombre}` : 'Biométrico: acceso denegado');
        if (r.permitido) { e.persona = p; abrirEntrada(); }
        setTimeout(() => dialogo.close(), 1100);
      } catch (er) { res.textContent = er.message; res.className = 'negado'; lista.querySelectorAll('button').forEach((x) => { x.disabled = false; }); }
    };
    lista.append(b);
  }
}
$('#cerrar-bio').onclick = () => dialogo.close();
dialogo.addEventListener('close', () => lienzo.focus());

function salir() {
  abrirEntrada();
  if (!e.persona) return;
  anotar(`Biométrico: salió ${e.persona.nombre}`);
  enviar('/accesos', { credencial: e.persona.credencial, tipo: 'salida' }).catch(() => {});
  e.persona = null;
}
function cambiarModo(cam, modo) {
  e.modos[cam] = modo;
  mundo.climas[cam].luz.color.set(modo === 'normal' ? '#003DA5' : '#C8102E');
  $(cam === NATURAL ? '#modo-natural' : '#modo-acelerada').value = modo;
}

const objetos = [
  { pos: new THREE.Vector3(LECTOR.x, LECTOR.y, LECTOR.z + 0.04), texto: () => 'Usar lector biométrico', usar: usarLector },
  { pos: new THREE.Vector3(PULSADOR.x, PULSADOR.y, PULSADOR.z - 0.04), texto: () => 'Marcar salida y abrir', usar: salir },
  ...['natural', 'acelerada'].map((id) => ({
    get pos() { // el picaporte se mueve con la hoja
      const p = puertas[id]; const a = p.b - p.a;
      return new THREE.Vector3(a - 0.1, 1.2, 0).applyAxisAngle(new THREE.Vector3(0, 1, 0), p.eje.rotation.y).add(p.eje.position);
    },
    texto: () => `${puertas[id].abierta ? 'Cerrar' : 'Abrir'} ${puertas[id].camara}`, usar: () => moverPuerta(id),
  })),
  ...CAMARAS.map((c) => ({
    pos: mundo.climas[c].posicion, texto: () => `Climatizador: ${NOMBRE_MODO[e.modos[c]]} (cambiar)`,
    usar: () => { cambiarModo(c, MODOS[(MODOS.indexOf(e.modos[c]) + 1) % MODOS.length]); anotar(`Climatizador ${c}: ${NOMBRE_MODO[e.modos[c]]}`); },
  })),
  ...CAMARAS.map((c) => ({
    pos: mundo.visores[c].posicion, usar: null,
    texto: () => `Datalogger ${DATALOGGERS[c].punto}: ${e.lecturas[c].temperatura.toFixed(1)} °C · ${e.lecturas[c].humedad.toFixed(1)} %`,
  })),
];
let apuntado = null;
function buscarObjeto() {
  apuntado = null;
  if (!enPlanta) {
    const frente = camara.getWorldDirection(new THREE.Vector3());
    let mejor = 0.86;
    for (const o of objetos) {
      const d = o.pos.clone().sub(camara.position); const dist = d.length();
      if (dist > 1.9) continue;
      if (salaEn(o.pos.x, o.pos.z) !== salaEn(camara.position.x, camara.position.z) && !o.texto().match(/Abrir|Cerrar/)) continue;
      const c = d.normalize().dot(frente);
      if (c > mejor) { mejor = c; apuntado = o; }
    }
  }
  const caja = $('#accion');
  caja.style.display = apuntado ? 'block' : 'none';
  if (apuntado) caja.innerHTML = (apuntado.usar ? '<kbd>E</kbd>' : '') + esc(apuntado.texto());
}
const usar = () => { if (apuntado?.usar && !dialogo.open) { if (espectador && apuntado.usar !== usarLector) anotar(espectador); else apuntado.usar(); } };

// ---------- Controles ----------
const teclas = new Set();
const MOVER = ['KeyW', 'KeyA', 'KeyS', 'KeyD', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'ShiftLeft'];
addEventListener('keydown', (ev) => {
  if (dialogo.open || ev.target.tagName === 'SELECT') return;
  if (MOVER.includes(ev.code)) { teclas.add(ev.code); ev.preventDefault(); if (enPlanta) irA('entrada'); }
  if (ev.code === 'KeyE' && !ev.repeat) usar();
});
addEventListener('keyup', (ev) => teclas.delete(ev.code));
addEventListener('blur', () => teclas.clear());
let arrastre = null;
const girar = (dx, dy) => {
  e.jugador.yaw -= dx * 0.0024;
  e.jugador.pitch = Math.max(-1.35, Math.min(1.35, e.jugador.pitch - dy * 0.0024));
};
lienzo.addEventListener('pointerdown', (ev) => {
  lienzo.focus();
  if (enPlanta) return;
  arrastre = [ev.clientX, ev.clientY];
  if (ev.pointerType === 'mouse') { try { lienzo.requestPointerLock()?.catch?.(() => {}); } catch { /* sin bloqueo: se arrastra */ } }
});
addEventListener('pointermove', (ev) => {
  if (enPlanta) return;
  if (document.pointerLockElement === lienzo) girar(ev.movementX, ev.movementY);
  else if (arrastre) { girar((ev.clientX - arrastre[0]) * 1.6, (ev.clientY - arrastre[1]) * 1.6); arrastre = [ev.clientX, ev.clientY]; }
});
addEventListener('pointerup', () => { arrastre = null; });
document.querySelectorAll('#tactil [data-tecla]').forEach((b) => {
  b.onpointerdown = () => { if (enPlanta) irA('entrada'); teclas.add(b.dataset.tecla); };
  b.onpointerup = b.onpointerleave = b.onpointercancel = () => teclas.delete(b.dataset.tecla);
});
$('#usar').onclick = usar;

const VISTAS = {
  entrada: { x: 0.85, z: 7.6, yaw: 0, pitch: 0 },
  natural: { x: 0.25, z: -1.0, yaw: 0, pitch: -0.05 },
  acelerada: { x: -0.35, z: 1.0, yaw: Math.PI / 2, pitch: -0.1 },
};
function irA(v) {
  enPlanta = v === 'planta';
  mundo.techos.visible = !enPlanta;
  camara.fov = enPlanta ? 20 : 68; camara.updateProjectionMatrix();
  $('#mira').style.display = enPlanta ? 'none' : '';
  if (!enPlanta) Object.assign(e.jugador, VISTAS[v]);
  lienzo.focus();
}
document.querySelectorAll('[data-vista]').forEach((b) => { b.onclick = () => irA(b.dataset.vista); });
const marcarRitmo = () => document.querySelectorAll('[data-ritmo]').forEach((x) => x.classList.toggle('activo', Number(x.dataset.ritmo) === e.ritmo));
document.querySelectorAll('[data-ritmo]').forEach((b) => { b.onclick = () => { e.ritmo = Number(b.dataset.ritmo); marcarRitmo(); }; });
marcarRitmo();
if (matchMedia('(max-width: 900px)').matches) $('#controles').open = false; // en pantallas pequeñas taparía la escena
for (const [id, cam] of [['#modo-natural', NATURAL], ['#modo-acelerada', ACELERADA]]) {
  $(id).innerHTML = MODOS.map((m) => `<option value="${m}">${NOMBRE_MODO[m]}</option>`).join('');
  $(id).onchange = (ev) => { cambiarModo(cam, ev.target.value); anotar(`Climatizador ${cam}: ${NOMBRE_MODO[ev.target.value]}`); };
  cambiarModo(cam, e.modos[cam]);
}

// ---------- Movimiento ----------
const RADIO = 0.2;
function choca(x, z) {
  const toca = ([x0, x1, z0, z1]) => {
    const dx = x - Math.max(x0, Math.min(x, x1)); const dz = z - Math.max(z0, Math.min(z, z1));
    return dx * dx + dz * dz < RADIO * RADIO;
  };
  if (Math.abs(x) > 4.5 || z > 9.5 || z < -7) return true;
  if (z > 5.7 && (x < -2 || x > 4)) return true;
  if (z <= 5.6 && salaEn(x, z) === 'Pasillo' && !Object.values(puertas).some((p) => toca(p.caja))) return true;
  return mundo.colisiones.some(toca) || Object.values(puertas).some((p) => p.avance < 0.75 && toca(p.caja));
}
function caminar(dt) {
  const j = e.jugador; const t = (...c) => c.some((k) => teclas.has(k));
  const f = (t('KeyW', 'ArrowUp') ? 1 : 0) - (t('KeyS', 'ArrowDown') ? 1 : 0);
  const l = (t('KeyD', 'ArrowRight') ? 1 : 0) - (t('KeyA', 'ArrowLeft') ? 1 : 0);
  if (!f && !l) return;
  const v = (t('ShiftLeft') ? 2.6 : 1.5) * dt / Math.hypot(f, l);
  const nx = j.x + (-Math.sin(j.yaw) * f + Math.cos(j.yaw) * l) * v;
  const nz = j.z + (-Math.cos(j.yaw) * f - Math.sin(j.yaw) * l) * v;
  if (!choca(nx, j.z)) j.x = nx;
  if (!choca(j.x, nz)) j.z = nz;
}

// ---------- Bucle visual ----------
let previo = performance.now();
render.setAnimationLoop((ahora) => {
  const dt = Math.min((ahora - previo) / 1000, 0.05); previo = ahora;
  if (!dialogo.open && !enPlanta) caminar(dt);
  const pe = puertas.entrada;
  if (pe.abierta && ahora > cierreEntrada && Math.abs(e.jugador.z - pe.fijo) > 0.55) pe.abierta = false;
  for (const p of Object.values(puertas)) {
    p.avance = Math.max(0, Math.min(1, p.avance + (p.abierta ? dt : -dt) / 0.7));
    const s = p.avance * p.avance * (3 - 2 * p.avance);
    p.eje.rotation.y = p.base + p.giro * s;
    p.luzSensor?.color.set(p.avance > 0.02 ? '#C8102E' : '#003DA5');
  }
  if (enPlanta) {
    // Lente largo desde muy arriba: casi sin perspectiva, como el plano.
    const alto = 3 + 6.7 / Math.tan(THREE.MathUtils.degToRad(10)) * Math.max(1, 0.65 / camara.aspect);
    camara.position.set(-0.3, alto, -0.35); camara.rotation.set(-Math.PI / 2, 0, 0);
  } else {
    camara.position.set(e.jugador.x, 1.62, e.jugador.z); camara.rotation.set(e.jugador.pitch, e.jugador.yaw, 0);
  }
  buscarObjeto();
  render.render(mundo.escena, camara);
});

// ---------- Clima (cada segundo, también con la pestaña oculta) ----------
let ultimo = performance.now();
let envio = 0;
let firma = '';
setInterval(() => {
  const ahora = performance.now(); const dt = Math.min((ahora - ultimo) / 1000, 120); ultimo = ahora;
  if (!espectador) {
    for (const c of CAMARAS) {
      const p = parametros[c];
      e.lecturas[c] = avanzar(e.lecturas[c], {
        camara: c, tempNominal: p.temp_nominal, humNominal: p.hum_nominal, modo: e.modos[c],
        abierta: puertas[c === NATURAL ? 'natural' : 'acelerada'].abierta,
      }, dt * e.ritmo);
    }
  }
  for (const c of CAMARAS) mundo.visores[c].dibujar(e.lecturas[c], fueraDe(c));
  mundo.monitor.dibujar(e.lecturas, fueraDe);
  // El datalogger transmite cada 5 s, y de inmediato al cruzar un límite.
  const nueva = JSON.stringify(CAMARAS.map((c) => fueraDe(c)));
  if (ahora - envio > 5000 || nueva !== firma) {
    envio = ahora; firma = nueva;
    for (const c of CAMARAS) {
      const l = e.lecturas[c]; const r = (v) => Math.round((v + (Math.random() - 0.5) * 0.06) * 100) / 100;
      const f = fueraDe(c); const conRuido = { temperatura: r(l.temperatura), humedad: r(l.humedad) };
      const g = fueraDe(c, conRuido); // el ruido del sensor no debe cambiar de qué lado del límite está
      enviar('/lecturas', { camara: c, ...(f.t === g.t && f.h === g.h ? conRuido : { temperatura: l.temperatura, humedad: l.humedad }) }).catch(() => {});
    }
  }
  sessionStorage.setItem('leti_sim', JSON.stringify(e));
  pintarEstado();
}, 1000);

// ---------- Lo que dice el servidor ----------
async function consultar() {
  try {
    servidor = await api('GET', '/estado?origen=simulacion'); conectado = true;
    for (const p of servidor.parametros) if (parametros[p.camara]) parametros[p.camara] = p;
    if (espectador) { // reflejar lo que hace quien controla
      for (const l of servidor.ultimas) if (e.lecturas[l.camara]) e.lecturas[l.camara] = { temperatura: l.temperatura, humedad: l.humedad };
      for (const id of ['natural', 'acelerada']) { puertas[id].abierta = servidor.puertas.some((p) => p.camara === puertas[id].camara); e.abiertas[id] = puertas[id].abierta; }
    }
  } catch { conectado = false; }
  pintarAlarmas();
}
function pintarEstado() {
  const j = e.jugador;
  const f = (c, k) => { const o = fueraDe(c); return o[k] ? ' class="fuera"' : ''; };
  $('#estado').innerHTML = `<table>${CAMARAS.map((c) => `<tr><th>${c.replace('Cámara ', '')}</th><td${f(c, 't')}>${e.lecturas[c].temperatura.toFixed(1)} °C</td><td${f(c, 'h')}>${e.lecturas[c].humedad.toFixed(1)} %</td></tr>`).join('')}</table>
    <div class="linea">Estás en: <b>${enPlanta ? 'vista de planta' : esc(salaEn(j.x, j.z))}</b><br>Registrado: <b>${esc(e.persona?.nombre ?? 'nadie')}</b><br>
    ${conectado ? (espectador ? `Solo observas: ${esc(espectador)}` : 'Conectado a la aplicación') : '<b style="color:var(--rojo)">Sin conexión con la aplicación</b>'}</div>`;
}
function pintarAlarmas() {
  const activas = (servidor?.alarmas ?? []).filter((a) => !a.normalizada_en);
  const grupos = ['', 'Técnicos', 'Técnicos y Supervisores', 'Técnicos, Supervisores y Jefes'];
  $('#alarmas').style.display = activas.length ? 'block' : 'none';
  $('#alarmas').innerHTML = activas.slice(0, 3).map((a) => `<div><b>${esc(a.camara)}: ${a.variable} ${a.direccion === 'arriba' ? 'por arriba' : 'por debajo'} del parámetro</b><br>
    ${a.atendida_en ? `Atendida por ${esc(a.atendida_por)}` : `Nivel ${a.nivel}: ${grupos[a.nivel]}. Atiéndela en la pestaña Alarmas.`}</div>`).join('');
}

// Al arrancar, el servidor debe coincidir con esta simulación: se cierran puertas y salidas olvidadas.
(async () => {
  await consultar();
  if (servidor && !servidor.control) {
    for (const id of ['natural', 'acelerada']) {
      const abiertaAlla = servidor.puertas.some((p) => p.camara === puertas[id].camara);
      if (abiertaAlla !== puertas[id].abierta) enviar('/puertas', { camara: puertas[id].camara, abierta: puertas[id].abierta }).catch(() => {});
    }
    const dentro = servidor.presentes.split(', ').filter((n) => n && n !== e.persona?.nombre);
    if (dentro.length) {
      const personas = await api('GET', '/personal?origen=simulacion').catch(() => []);
      for (const p of personas) if (dentro.includes(p.nombre)) enviar('/accesos', { credencial: p.credencial, tipo: 'salida' }).catch(() => {});
    }
  }
  setInterval(consultar, 2000);
})();
pintarEstado();
anotar('Simulación iniciada');

// Acceso desde la consola para pruebas.
window.simulador = { estado: () => e, irA, usar, objetos, puertas, choca, colocar: (x, z, yaw = 0, pitch = 0) => { irA('entrada'); Object.assign(e.jugador, { x, z, yaw, pitch }); } };
