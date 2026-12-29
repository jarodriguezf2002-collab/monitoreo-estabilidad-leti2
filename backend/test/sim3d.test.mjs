// La escena 3D respeta el plano (RF-30, 31, 32) y la física responde a la puerta (RF-33).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as P from '../../web/sim3d/plano.js';
import { avanzar } from '../../web/sim3d/fisica.js';

const cerca = (a, b, tol = 0.002) => assert.ok(Math.abs(a - b) <= tol, `${a} ≠ ${b}`);

test('RF-30: medidas interiores del plano', () => {
  const n = P.SALAS[P.NATURAL]; const a = P.SALAS[P.ACELERADA];
  cerca(n.x1 - n.x0, 4.001); cerca(n.z1 - n.z0, 6.295);
  cerca(a.x1 - a.x0, 3.356); cerca(a.z1 - a.z0, 2.008);
  cerca(P.SALAS.Entrada.z1, 3.997 + 1.631);
  cerca(P.PUERTAS.natural.b - P.PUERTAS.natural.a, 0.869);
  cerca(2.83 - P.PUERTAS.natural.b, 1.199);
  cerca(P.PUERTAS.acelerada.b - P.PUERTAS.acelerada.a, 0.909);
  cerca(2.008 - P.PUERTAS.acelerada.b, 0.802);
  cerca(P.PUERTAS.entrada.b - P.PUERTAS.entrada.a, 0.909);
  cerca(1.802 - P.PUERTAS.entrada.b, 0.634);
});

test('RF-31: 27 + 4 racks, dentro de su cámara y sin solaparse', () => {
  const nums = (c) => P.RACKS.filter((r) => r.camara === c).map((r) => r.numero).sort((x, y) => x - y);
  assert.deepEqual(nums(P.NATURAL), Array.from({ length: 27 }, (_, i) => i + 1));
  assert.deepEqual(nums(P.ACELERADA), [1, 2, 3, 4]);
  for (const r of P.RACKS) {
    const s = P.SALAS[r.camara];
    assert.ok(r.x0 >= s.x0 - 1e-6 && r.x1 <= s.x1 + 1e-6 && r.z0 >= s.z0 - 1e-6 && r.z1 <= s.z1 + 1e-6, `rack ${r.numero}`);
    for (const o of P.RACKS) {
      if (o === r) continue;
      const solapa = Math.min(r.x1, o.x1) - Math.max(r.x0, o.x0) > 1e-3 && Math.min(r.z1, o.z1) - Math.max(r.z0, o.z0) > 1e-3;
      assert.ok(!solapa, `${r.camara}: ${r.numero} y ${o.numero}`);
    }
  }
  cerca(P.TIPOS_RACK.estandar.niveles.at(-1), 2.008);
});

test('RF-32: cada datalogger está en la unión de los racks señalados', () => {
  for (const [cam, d] of Object.entries(P.DATALOGGERS)) {
    for (const n of d.entre) {
      const r = P.RACKS.find((k) => k.camara === cam && k.numero === n);
      const dist = Math.hypot(Math.max(r.x0 - d.x, 0, d.x - r.x1), Math.max(r.z0 - d.z, 0, d.z - r.z1));
      assert.ok(dist < 0.08, `${cam} rack ${n}: ${dist}`);
    }
  }
});

test('RF-33: la puerta saca de rango, cerrar recupera y las fallas empujan a cada lado', () => {
  const c = { camara: P.NATURAL, tempNominal: 30, humNominal: 75, abierta: false, modo: 'normal' };
  let s = { temperatura: 30, humedad: 75 };
  s = avanzar(s, c, 3600); cerca(s.temperatura, 30, 1e-6);
  const abierta = avanzar(s, { ...c, abierta: true }, 120);
  assert.ok(abierta.temperatura < 28 && abierta.humedad < 70);
  const rec = avanzar(abierta, c, 1800);
  assert.ok(rec.temperatura > 28 && rec.humedad > 70);
  assert.ok(avanzar(s, { ...c, modo: 'sobrecalienta' }, 600).temperatura > 32);
  assert.ok(avanzar(s, { ...c, modo: 'apagado' }, 600).temperatura < 28);
});
