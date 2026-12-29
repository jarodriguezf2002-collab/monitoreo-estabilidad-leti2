// Modelo térmico simplificado de primer orden. Es ilustrativo: no sustituye el mapeo térmico.
export const ANTESALA = { temperatura: 24, humedad: 55 }; // supuesto D-5

// Constantes de tiempo en segundos: `clima` = recuperación del equipo, `puerta` = intercambio con la antesala.
const TIEMPOS = {
  'Cámara Natural': { climaT: 420, puertaT: 150, climaH: 300, puertaH: 110 },
  'Cámara Acelerada': { climaT: 360, puertaT: 100, climaH: 260, puertaH: 80 }, // menor volumen
};

export const MODOS = ['normal', 'apagado', 'sobrecalienta'];
export const NOMBRE_MODO = { normal: 'Operación normal', apagado: 'Falla: apagado', sobrecalienta: 'Falla: sobrecalienta' };

/**
 * Avanza `dt` segundos. `s` = {temperatura, humedad}; `c` = {camara, tempNominal, humNominal, abierta, modo}.
 */
export function avanzar(s, c, dt) {
  const k = TIEMPOS[c.camara];
  // Con el equipo apagado, las paredes aún ceden calor hacia la antesala (mucho más lento que una puerta).
  const meta = c.modo === 'apagado' ? ANTESALA
    : c.modo === 'sobrecalienta' ? { temperatura: c.tempNominal + 9, humedad: Math.min(95, c.humNominal + 14) }
      : { temperatura: c.tempNominal, humedad: c.humNominal };
  const mezclar = (v, objetivo, tClima, ambiente, tPuerta) => {
    const a = 1 / tClima;
    const b = c.abierta ? 1 / tPuerta : 0;
    const equilibrio = (objetivo * a + ambiente * b) / (a + b);
    return equilibrio + (v - equilibrio) * Math.exp(-(a + b) * dt); // solución exacta: estable con cualquier dt
  };
  return {
    temperatura: mezclar(s.temperatura, meta.temperatura, k.climaT, ANTESALA.temperatura, k.puertaT),
    humedad: mezclar(s.humedad, meta.humedad, k.climaH, ANTESALA.humedad, k.puertaH),
  };
}
