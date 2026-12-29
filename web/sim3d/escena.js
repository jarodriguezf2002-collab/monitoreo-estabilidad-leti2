// Construcción de la escena: paneles, racks, cestas, puertas y equipos.
import * as THREE from './vendor/three.module.js';
import {
  ACELERADA, ALTO, ALTO_PUERTA, CLIMATIZADORES, DATALOGGERS, ESCRITORIO, LECTOR, MUROS, NATURAL, PUERTAS, PULSADOR, RACKS, SALAS, TIPOS_RACK,
} from './plano.js';

const mat = (color, extra = {}) => new THREE.MeshStandardMaterial({ color, roughness: 0.75, ...extra });
const caja = (x0, x1, y0, y1, z0, z1, m) => {
  const o = new THREE.Mesh(new THREE.BoxGeometry(x1 - x0, y1 - y0, z1 - z0), m);
  o.position.set((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2);
  return o;
};
const GIRO_FRENTE = { '+z': 0, '+x': Math.PI / 2, '-z': Math.PI, '-x': -Math.PI / 2 };

/** Lienzo que se usa como textura y se puede redibujar. */
export function pantalla(ancho, alto, pintar) {
  const c = Object.assign(document.createElement('canvas'), { width: ancho, height: alto });
  const g = c.getContext('2d');
  const textura = new THREE.CanvasTexture(c);
  textura.colorSpace = THREE.SRGBColorSpace;
  textura.anisotropy = 4;
  const dibujar = (...a) => { g.clearRect(0, 0, ancho, alto); pintar(g, ...a); textura.needsUpdate = true; };
  return { textura, dibujar };
}
const plano = (w, h, textura) => new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ map: textura, toneMapped: false }));

/** Junta geometrías indexadas en una sola (basta para esta escena). */
function unir(geos) {
  const pos = []; const nor = []; const uv = []; const idx = [];
  for (const g of geos) {
    const base = pos.length / 3;
    pos.push(...g.attributes.position.array); nor.push(...g.attributes.normal.array); uv.push(...g.attributes.uv.array);
    for (const i of g.index.array) idx.push(base + i);
  }
  const r = new THREE.BufferGeometry();
  r.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  r.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
  r.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  r.setIndex(idx);
  return r;
}
function instanciar(geo, material, lista) {
  const m = new THREE.InstancedMesh(geo, material, lista.length);
  lista.forEach((e, i) => { m.setMatrixAt(i, e.matriz); if (e.color !== undefined) m.setColorAt(i, new THREE.Color(e.color)); });
  m.frustumCulled = false;
  return m;
}
const pseudo = (n) => { const x = Math.sin(n * 127.1) * 43758.5453; return x - Math.floor(x); };

function texturaPanel() {
  const p = pantalla(256, 256, (g) => {
    g.fillStyle = '#f7f7f5'; g.fillRect(0, 0, 256, 256);
    g.fillStyle = '#d4d6d8'; g.fillRect(0, 0, 2, 256);
    g.fillStyle = '#ffffff'; g.fillRect(2, 0, 2, 256);
  });
  p.dibujar();
  p.textura.wrapS = p.textura.wrapT = THREE.RepeatWrapping;
  return p.textura;
}

// Cesta calada como las de las fotos: 1 × 1 × 1, se escala por instancia.
function geometriaCesta() {
  const lado = (w, h, x, y, z, ry, rx = 0) => new THREE.PlaneGeometry(w, h).rotateX(rx).rotateY(ry).translate(x, y, z);
  const calado = unir([lado(1, 1, 0, 0.5, 0.5, 0), lado(1, 1, 0, 0.5, -0.5, Math.PI), lado(1, 1, 0.5, 0.5, 0, Math.PI / 2), lado(1, 1, -0.5, 0.5, 0, -Math.PI / 2)]);
  const barra = (w, h, d, x, y, z) => new THREE.BoxGeometry(w, h, d).translate(x, y, z);
  const solido = unir([
    barra(1, 0.05, 1, 0, 0.025, 0),
    barra(1.05, 0.12, 0.05, 0, 0.95, 0.5), barra(1.05, 0.12, 0.05, 0, 0.95, -0.5),
    barra(0.05, 0.12, 1.05, 0.5, 0.95, 0), barra(0.05, 0.12, 1.05, -0.5, 0.95, 0),
  ]);
  return { calado, solido };
}
function texturaCalado() {
  const p = pantalla(256, 128, (g) => {
    g.fillStyle = '#ffffff'; g.fillRect(0, 0, 256, 128);
    for (let f = 0; f < 3; f++) for (let c = 0; c < 12; c++) g.clearRect(9 + c * 20.3, 24 + f * 32, 11, 24);
  });
  p.dibujar();
  return p.textura;
}
function texturaMedicamento() {
  const p = pantalla(128, 64, (g) => {
    g.fillStyle = '#ffffff'; g.fillRect(0, 0, 128, 64);
    g.fillStyle = '#9aa7b5'; g.fillRect(0, 0, 128, 14); g.fillRect(8, 24, 70, 8); g.fillRect(8, 38, 46, 5);
    g.fillStyle = '#c5ccd3'; g.fillRect(92, 24, 28, 28);
  });
  p.dibujar();
  return p.textura;
}

export function construirEscena() {
  const escena = new THREE.Scene();
  escena.background = new THREE.Color('#dfe5ec');
  const colisiones = []; // [x0, x1, z0, z1]

  // ---------- Pisos y techos ----------
  const losa = (s, y, m) => caja(s.x0 - 0.07, s.x1 + 0.07, y - 0.02, y, s.z0 - 0.07, s.z1 + 0.07, m);
  const epoxi = (c) => mat(c, { roughness: 0.32, metalness: 0.05 });
  escena.add(losa(SALAS[NATURAL], 0, epoxi('#9aa1a6')), losa(SALAS[ACELERADA], 0.001, epoxi('#1f6fb8')),
    losa(SALAS.Antesala, 0.002, epoxi('#b4b9bd')), losa(SALAS.Entrada, 0.003, epoxi('#b4b9bd')));
  escena.add(caja(-6, 6, -0.03, -0.021, -9, 11, mat('#c9ccd0')));
  const techos = new THREE.Group();
  for (const s of Object.values(SALAS)) techos.add(losa(s, ALTO + 0.02, mat('#eceded')));
  escena.add(techos);

  // ---------- Paneles ----------
  const tex = texturaPanel();
  const panel = (x0, x1, y0, y1, z0, z1) => {
    const t = tex.clone(); t.repeat.set(Math.max(x1 - x0, z1 - z0) / 1.15, 1);
    escena.add(caja(x0, x1, y0, y1, z0, z1, mat('#ffffff', { map: t, roughness: 0.55 })));
  };
  for (const [x0, x1, z0, z1] of MUROS) { panel(x0, x1, 0, ALTO, z0, z1); colisiones.push([x0, x1, z0, z1]); }

  // ---------- Luces ----------
  escena.add(new THREE.HemisphereLight('#ffffff', '#aab2ba', 1.7));
  const tubo = new THREE.MeshBasicMaterial({ color: '#ffffff', toneMapped: false });
  const N = SALAS[NATURAL]; const A = SALAS[ACELERADA];
  const luz = (x, z, i, d) => { const l = new THREE.PointLight('#fffdf5', i, d, 1.6); l.position.set(x, ALTO - 0.25, z); escena.add(l); };
  for (const x of [0.59, 1.92, 3.25]) techos.add(caja(N.x0 + x, N.x0 + x + 0.15, ALTO - 0.05, ALTO - 0.001, N.z0 + 2.24, N.z0 + 4.05, tubo));
  luz(N.x0 + 2, N.z0 + 1, 5, 8); luz(N.x0 + 2, N.z0 + 4.2, 6, 8);
  techos.add(caja(A.x0 + 1.1, A.x0 + 2.3, ALTO - 0.05, ALTO - 0.001, 0.93, 1.08, tubo)); luz(A.x0 + 1.7, 1, 5, 6);
  techos.add(caja(1.3, 1.45, ALTO - 0.05, ALTO - 0.001, 1.4, 2.6, tubo)); luz(1.4, 2, 5, 7);
  luz(0.9, 7.6, 5, 7);

  // ---------- Racks, cestas y medicamentos (instanciados) ----------
  const postes = []; const entrepanos = []; const cestas = []; const medicinas = []; const sombras = [];
  const matriz = (x, y, z, sx, sy, sz, ry = 0) => new THREE.Matrix4().compose(
    new THREE.Vector3(x, y, z), new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 1, 0), ry), new THREE.Vector3(sx, sy, sz));
  const COLOR_CESTA = ['#3ddc2f', '#3ddc2f', '#3ddc2f', '#a3122c', '#24408f'];
  const TINTE = ['#ffffff', '#ffe3d1', '#d8e6ff', '#fff6cf', '#e2f5df', '#ffd9d9'];
  let semilla = 1;
  for (const r of RACKS) {
    const t = TIPOS_RACK[r.tipo];
    const cx = (r.x0 + r.x1) / 2; const cz = (r.z0 + r.z1) / 2;
    const ry = GIRO_FRENTE[r.frente];
    const local = (lx, y, lz) => { // lx a lo largo del rack, lz hacia el pasillo
      const v = new THREE.Vector3(lx, y, lz).applyAxisAngle(new THREE.Vector3(0, 1, 0), ry);
      return [cx + v.x, y, cz + v.z];
    };
    for (const sx of [-1, 1]) for (const sz of [-1, 1]) {
      postes.push({ matriz: matriz(...local(sx * (t.largo / 2 - 0.016), t.alto / 2, sz * (t.fondo / 2 - 0.016)), 0.03, t.alto, 0.03, ry) });
    }
    for (const y of t.niveles) entrepanos.push({ matriz: matriz(...local(0, y - 0.015, 0), t.largo - 0.004, 0.03, t.fondo - 0.004, ry) });
    sombras.push({ matriz: matriz(cx, 0.006, cz, t.largo + 0.12, 1, t.fondo + 0.12, ry) });
    // Cestas en todos los entrepaños menos el superior, como en las fotos.
    const ancho = (t.largo - 0.09) / 4; const fondo = t.fondo - 0.05;
    t.niveles.filter((y) => y < 1.9).forEach((y, nivel) => {
      for (let k = 0; k < 4; k++) {
        const s = semilla++;
        const x = -t.largo / 2 + 0.045 + ancho * (k + 0.5);
        const color = COLOR_CESTA[Math.floor(pseudo(r.numero * 7 + nivel) * COLOR_CESTA.length)];
        const m = matriz(...local(x, y, 0), ancho - 0.018, 0.125, fondo, ry);
        cestas.push({ matriz: m, color });
        const cuantas = 3 + Math.floor(pseudo(s) * 4);
        for (let q = 0; q < cuantas; q++) {
          const w = 0.045 + pseudo(s + q * 3.3) * 0.03; const h = 0.09 + pseudo(s + q * 5.1) * 0.05;
          const col = q % 3; const f = Math.floor(q / 3);
          medicinas.push({
            matriz: matriz(...local(x + (col - 1) * 0.058, y + 0.008 + h / 2, (f - 0.5) * fondo * 0.42 + (pseudo(s + q) - 0.5) * 0.02), Math.min(w, 0.055), h, fondo * 0.34, ry + (pseudo(s * 2 + q) - 0.5) * 0.12),
            color: TINTE[Math.floor(pseudo(s * 3 + q) * TINTE.length)],
          });
        }
      }
    });
    colisiones.push([r.x0, r.x1, r.z0, r.z1]);
  }
  const cubo = new THREE.BoxGeometry(1, 1, 1);
  const acero = mat('#5d656c', { roughness: 0.5, metalness: 0.45 });
  escena.add(instanciar(cubo, acero, postes), instanciar(cubo, mat('#4a5157', { roughness: 0.55, metalness: 0.35 }), entrepanos));
  const { calado, solido } = geometriaCesta();
  escena.add(instanciar(calado, new THREE.MeshStandardMaterial({ map: texturaCalado(), alphaTest: 0.5, side: THREE.DoubleSide, roughness: 0.6 }), cestas));
  escena.add(instanciar(solido, mat('#ffffff', { roughness: 0.6 }), cestas));
  escena.add(instanciar(cubo, new THREE.MeshStandardMaterial({ map: texturaMedicamento(), roughness: 0.8 }), medicinas));
  escena.add(instanciar(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: '#000000', transparent: true, opacity: 0.16, depthWrite: false }), sombras));

  // Número de cada rack en el frente, según el plano.
  for (const r of RACKS) {
    const p = pantalla(128, 80, (g) => {
      g.fillStyle = '#ffffff'; g.fillRect(0, 0, 128, 80); g.strokeStyle = '#666666'; g.lineWidth = 4; g.strokeRect(2, 2, 124, 76);
      g.fillStyle = '#003DA5'; g.font = 'bold 50px Segoe UI, Arial'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(r.numero, 64, 43);
    });
    p.dibujar();
    const e = plano(0.11, 0.069, p.textura);
    const ry = GIRO_FRENTE[r.frente]; const f = TIPOS_RACK[r.tipo].fondo / 2 + 0.004;
    e.position.set((r.x0 + r.x1) / 2 + Math.sin(ry) * f, 1.755, (r.z0 + r.z1) / 2 + Math.cos(ry) * f);
    e.rotation.y = ry;
    escena.add(e);
  }

  // ---------- Puertas con sensor magnético ----------
  const led = () => new THREE.MeshBasicMaterial({ color: '#003DA5', toneMapped: false });
  const puertas = {};
  for (const [id, d] of Object.entries(PUERTAS)) {
    const ancho = d.b - d.a; const x = d.eje === 'x';
    const e = 0.035;
    panel(...(x ? [d.a, d.b, ALTO_PUERTA, ALTO, d.fijo - e, d.fijo + e] : [d.fijo - e, d.fijo + e, ALTO_PUERTA, ALTO, d.a, d.b]));
    const marco = mat('#8b9299', { metalness: 0.5, roughness: 0.4 });
    const pieza = (a0, a1, y0, y1) => escena.add(x ? caja(a0, a1, y0, y1, d.fijo - 0.05, d.fijo + 0.05, marco) : caja(d.fijo - 0.05, d.fijo + 0.05, y0, y1, a0, a1, marco));
    pieza(d.a - 0.03, d.a, 0, ALTO_PUERTA + 0.03); pieza(d.b, d.b + 0.03, 0, ALTO_PUERTA + 0.03); pieza(d.a, d.b, ALTO_PUERTA, ALTO_PUERTA + 0.03);

    // La hoja se construye desde la bisagra hacia +X local; el grupo la orienta y la gira.
    const eje = new THREE.Group();
    const bis = d.bisagra === 'a' ? d.a : d.b;
    eje.position.set(x ? bis : d.fijo, 0, x ? d.fijo : bis);
    const base = (d.bisagra === 'a' ? 0 : Math.PI) + (x ? 0 : -Math.PI / 2);
    eje.rotation.y = base;
    eje.add(caja(0.004, ancho - 0.004, 0.01, ALTO_PUERTA - 0.004, -0.022, 0.022, mat('#f4f5f6', { roughness: 0.5 })));
    const metal = mat('#aeb4ba', { metalness: 0.8, roughness: 0.3 });
    for (const s of [-1, 1]) {
      eje.add(caja(ancho - 0.12, ancho - 0.09, 0.92, 1.18, s * 0.05 - 0.01, s * 0.05 + 0.01, metal));
    }
    if (d.camara) {
      const letrero = pantalla(512, 256, (g) => {
        g.fillStyle = '#003DA5'; g.fillRect(0, 0, 512, 256); g.fillStyle = '#ffffff'; g.textAlign = 'center';
        g.font = 'bold 58px Segoe UI, Arial'; g.fillText('CÁMARA', 256, 105); g.fillText(id === 'natural' ? 'NATURAL' : 'ACELERADA', 256, 180);
      });
      letrero.dibujar();
      // El lado que mira a la antesala.
      const haciaAntesala = new THREE.Vector3(x ? 0 : 1, 0, x ? 1 : 0).applyAxisAngle(new THREE.Vector3(0, 1, 0), -base).z > 0 ? 1 : -1;
      const l = plano(0.46, 0.23, letrero.textura);
      l.position.set(ancho / 2, 1.55, haciaAntesala * 0.024); l.rotation.y = haciaAntesala > 0 ? 0 : Math.PI;
      eje.add(l);
    }
    let luzSensor = null;
    if (d.camara) {
      // Imán en la hoja y contacto en el marco, del lado de la antesala.
      const lado = x ? 1 : 1;
      const desp = 0.062 * lado; const blanco = mat('#fafafa');
      const pos = d.bisagra === 'a' ? d.b - 0.16 : d.a + 0.16;
      luzSensor = led();
      const cuerpo = x ? caja(pos - 0.045, pos + 0.045, ALTO_PUERTA + 0.002, ALTO_PUERTA + 0.028, d.fijo + desp - 0.012, d.fijo + desp + 0.012, blanco)
        : caja(d.fijo + desp - 0.012, d.fijo + desp + 0.012, ALTO_PUERTA + 0.002, ALTO_PUERTA + 0.028, pos - 0.045, pos + 0.045, blanco);
      const punto = new THREE.Mesh(new THREE.SphereGeometry(0.011, 12, 8), luzSensor);
      punto.position.copy(cuerpo.position); punto.position[x ? 'z' : 'x'] += 0.014;
      const signo = new THREE.Vector3(x ? 0 : 1, 0, x ? 1 : 0).applyAxisAngle(new THREE.Vector3(0, 1, 0), -base).z > 0 ? 1 : -1;
      eje.add(caja(ancho - 0.205, ancho - 0.115, ALTO_PUERTA - 0.04, ALTO_PUERTA - 0.012, signo * 0.032 - 0.01, signo * 0.032 + 0.01, blanco));
      escena.add(cuerpo, punto);
    }
    escena.add(eje);
    puertas[id] = {
      ...d, id, eje, base, luzSensor, abierta: false, avance: 0,
      caja: x ? [d.a, d.b, d.fijo - 0.03, d.fijo + 0.03] : [d.fijo - 0.03, d.fijo + 0.03, d.a, d.b],
    };
  }

  // ---------- Pantallas sobre cada puerta y dataloggers ----------
  const visores = {};
  const pintarVisor = (g, nombre, l, fuera) => {
    g.fillStyle = '#ffffff'; g.fillRect(0, 0, 512, 160); g.fillStyle = '#003DA5'; g.fillRect(0, 0, 512, 44);
    g.fillStyle = '#ffffff'; g.font = 'bold 28px Segoe UI, Arial'; g.textAlign = 'center'; g.fillText(nombre.toUpperCase(), 256, 32);
    g.font = 'bold 62px Segoe UI, Arial';
    g.fillStyle = fuera.t ? '#C8102E' : '#003DA5'; g.fillText(`${l.temperatura.toFixed(1)} °C`, 142, 124);
    g.fillStyle = fuera.h ? '#C8102E' : '#003DA5'; g.fillText(`${l.humedad.toFixed(1)} %`, 378, 124);
  };
  const pintarLogger = (g, l, fuera) => {
    g.fillStyle = '#e9ece8'; g.fillRect(0, 0, 256, 256); g.fillStyle = '#222222'; g.textAlign = 'center';
    g.font = 'bold 74px Segoe UI, Arial'; g.fillText(`${l.temperatura.toFixed(1)}°`, 128, 104); g.fillText(`${Math.round(l.humedad)}%`, 128, 194);
    g.font = '24px Segoe UI, Arial'; g.fillText(fuera.t || fuera.h ? 'FUERA DE RANGO' : 'AM102 · LoRaWAN', 128, 238);
  };
  for (const cam of [NATURAL, ACELERADA]) {
    const visor = pantalla(512, 160, (g, l, f) => pintarVisor(g, cam, l, f));
    const v = plano(0.62, 0.194, visor.textura);
    const p = PUERTAS[cam === NATURAL ? 'natural' : 'acelerada']; const c = (p.a + p.b) / 2;
    if (p.eje === 'x') v.position.set(c, 2.36, 0.004); else { v.position.set(0.004, 2.36, c); v.rotation.y = Math.PI / 2; }
    escena.add(v);

    const d = DATALOGGERS[cam]; const ry = GIRO_FRENTE[d.frente];
    const lcd = pantalla(256, 256, pintarLogger);
    const g = new THREE.Group();
    const cuerpo = new THREE.Mesh(new THREE.BoxGeometry(0.074, 0.074, 0.022), mat('#ffffff', { roughness: 0.4 }));
    const cara = plano(0.058, 0.058, lcd.textura); cara.position.z = 0.0115;
    const luzMat = led(); const luzL = new THREE.Mesh(new THREE.SphereGeometry(0.004, 10, 8), luzMat); luzL.position.set(0.03, -0.031, 0.012);
    g.add(cuerpo, cara, luzL);
    g.position.set(d.x + Math.sin(ry) * 0.014, d.y + 0.04, d.z + Math.cos(ry) * 0.014); g.rotation.y = ry;
    escena.add(g);
    visores[cam] = { dibujar: (l, f) => { visor.dibujar(l, f); lcd.dibujar(l, f); luzMat.color.set(f.t || f.h ? '#C8102E' : '#003DA5'); }, posicion: g.position };
  }

  // ---------- Climatizadores ----------
  const climas = {};
  for (const [cam, c] of Object.entries(CLIMATIZADORES)) {
    const g = new THREE.Group(); const luzC = led();
    const w = c.x1 - c.x0; const p = c.z1 - c.z0; const enX = c.frente === '+x';
    const L = enX ? p : w; const F = enX ? w : p;
    g.position.set((c.x0 + c.x1) / 2, 0, (c.z0 + c.z1) / 2); g.rotation.y = GIRO_FRENTE[c.frente];
    g.add(caja(-L / 2, L / 2, 0.05, 0.42, -F / 2, F / 2, mat('#d9dcde', { metalness: 0.3 })));
    g.add(caja(-L / 2 + 0.03, L / 2 - 0.03, 0.42, 0.86, -F / 2 + 0.05, F / 2 - 0.06, mat('#8e1b26', { roughness: 0.5 })));
    const rejilla = mat('#2b2f33');
    for (let i = 0; i < 7; i++) g.add(caja(-L / 2 + 0.07, L / 2 - 0.07, 0.49 + i * 0.047, 0.505 + i * 0.047, F / 2 - 0.062, F / 2 - 0.05, rejilla));
    const p1 = new THREE.Mesh(new THREE.SphereGeometry(0.014, 12, 8), luzC); p1.position.set(-L / 2 + 0.07, 0.3, F / 2 + 0.004); g.add(p1);
    escena.add(g); colisiones.push([c.x0, c.x1, c.z0, c.z1]);
    climas[cam] = { luz: luzC, posicion: new THREE.Vector3(g.position.x, 0.7, g.position.z) };
  }

  // ---------- Puesto de trabajo y gateway ----------
  const D = ESCRITORIO; const madera = mat('#e8dcc3');
  escena.add(caja(D.x0, D.x1, 0.7, 0.73, D.z0, D.z1, madera), caja(D.x0 + 0.05, D.x1 - 0.05, 0.18, 0.2, D.z0 + 0.05, D.z1 - 0.05, madera));
  for (const x of [D.x0 + 0.03, D.x1 - 0.05]) for (const z of [D.z0 + 0.03, D.z1 - 0.05]) escena.add(caja(x, x + 0.02, 0, 0.7, z, z + 0.02, mat('#222222')));
  colisiones.push([D.x0, D.x1, D.z0, D.z1]);
  escena.add(caja(0.1, 0.42, 0.73, 0.83, 3.4, 3.72, mat('#26292c')));
  escena.add(caja(0.17, 0.2, 0.86, 1.18, 3.36, 3.78, mat('#1d1f21')));
  const monitor = pantalla(512, 384, (g, lecturas, params) => {
    g.fillStyle = '#EDEDED'; g.fillRect(0, 0, 512, 384); g.fillStyle = '#003DA5'; g.fillRect(0, 0, 512, 54);
    g.fillStyle = '#ffffff'; g.font = 'bold 24px Segoe UI, Arial'; g.fillText('MONITOREO DE ESTABILIDAD', 18, 36);
    [NATURAL, ACELERADA].forEach((cam, i) => {
      const y = 74 + i * 152; g.fillStyle = '#ffffff'; g.fillRect(18, y, 476, 138);
      g.fillStyle = '#003DA5'; g.font = 'bold 24px Segoe UI, Arial'; g.fillText(cam, 34, y + 34);
      g.font = 'bold 44px Segoe UI, Arial'; const f = params(cam);
      g.fillStyle = f.t ? '#C8102E' : '#003DA5'; g.fillText(`${lecturas[cam].temperatura.toFixed(1)} °C`, 34, y + 98);
      g.fillStyle = f.h ? '#C8102E' : '#003DA5'; g.fillText(`${lecturas[cam].humedad.toFixed(1)} %`, 270, y + 98);
    });
  });
  const pm = plano(0.4, 0.3, monitor.textura); pm.position.set(0.2005, 1.02, 3.57); pm.rotation.y = Math.PI / 2; escena.add(pm);
  // Gateway UG65
  escena.add(caja(0.14, 0.3, 0.73, 0.79, 3.8, 3.9, mat('#ffffff')), caja(0.14, 0.3, 0.752, 0.766, 3.798, 3.902, mat('#222222')));
  const antena = new THREE.Mesh(new THREE.CylinderGeometry(0.008, 0.008, 0.19, 12), mat('#f3f3f3')); antena.position.set(0.32, 0.86, 3.85); escena.add(antena);
  // Silla
  const negro = mat('#1c1e20', { roughness: 0.9 });
  escena.add(caja(0.2, 0.62, 0.43, 0.49, 2.72, 3.12, negro), caja(0.22, 0.6, 0.55, 0.92, 2.7, 2.74, negro));
  for (const [x, z] of [[0.22, 2.74], [0.58, 2.74], [0.22, 3.08], [0.58, 3.08]]) escena.add(caja(x, x + 0.02, 0, 0.43, z, z + 0.02, negro));
  colisiones.push([0.2, 0.62, 2.7, 3.12]);

  // ---------- Lector biométrico y pulsador de salida ----------
  const bio = pantalla(256, 320, (g, estado = 'listo') => {
    g.fillStyle = '#1d1f21'; g.fillRect(0, 0, 256, 320);
    g.fillStyle = '#ffffff'; g.font = 'bold 24px Segoe UI, Arial'; g.textAlign = 'center';
    g.fillText({ listo: 'COLOQUE SU DEDO', permitido: 'BIENVENIDO', negado: 'NO RECONOCIDO' }[estado], 128, 48);
    g.strokeStyle = { listo: '#7fb0ff', permitido: '#ffffff', negado: '#C8102E' }[estado]; g.lineWidth = 7; g.lineCap = 'round';
    for (let i = 0; i < 5; i++) { g.beginPath(); g.ellipse(128, 200, 16 + i * 16, 22 + i * 18, 0, Math.PI * (0.95 - i * 0.03), Math.PI * (2.2 + i * 0.02)); g.stroke(); }
  });
  bio.dibujar();
  escena.add(caja(LECTOR.x - 0.065, LECTOR.x + 0.065, LECTOR.y - 0.085, LECTOR.y + 0.085, LECTOR.z, LECTOR.z + 0.035, mat('#2a2d30', { roughness: 0.4 })));
  const cb = plano(0.112, 0.14, bio.textura); cb.position.set(LECTOR.x, LECTOR.y, LECTOR.z + 0.036); escena.add(cb);
  const rotulo = pantalla(820, 256, (g, logo) => {
    g.fillStyle = '#ffffff'; g.fillRect(0, 0, 820, 256); g.fillStyle = '#003DA5'; g.font = 'bold 54px Segoe UI, Arial'; g.fillText('CÁMARAS DE', 420, 112); g.fillText('ESTABILIDAD', 420, 182);
    if (logo) g.drawImage(logo, 24, 128 - 180 * logo.height / logo.width, 360, 360 * logo.height / logo.width);
  });
  rotulo.dibujar();
  const img = new Image(); img.onload = () => rotulo.dibujar(img); img.src = 'logo.png';
  const pr = plano(1.04, 0.325, rotulo.textura); pr.position.set(0.72, 2.42, 5.628 + 0.071); escena.add(pr);
  escena.add(caja(PULSADOR.x - 0.04, PULSADOR.x + 0.04, PULSADOR.y - 0.06, PULSADOR.y + 0.06, PULSADOR.z - 0.02, PULSADOR.z, mat('#f0f0f0')));
  const boton = new THREE.Mesh(new THREE.CylinderGeometry(0.022, 0.022, 0.012, 20).rotateX(Math.PI / 2), mat('#003DA5')); boton.position.set(PULSADOR.x, PULSADOR.y, PULSADOR.z - 0.026); escena.add(boton);

  return { escena, techos, colisiones, puertas, visores, climas, monitor, bio };
}
