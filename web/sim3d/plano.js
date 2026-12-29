// Geometría tomada de los planos "Cámara de estabilidad + racks" 1 y 2 (metros).
// Origen: esquina interior noroeste de la antesala. X = este, Z = sur, Y = arriba.

export const NATURAL = 'Cámara Natural';
export const ACELERADA = 'Cámara Acelerada';
export const ALTO = 2.959; // Acotado solo para la Natural; se asume igual en el resto (D-3).
const M = 0.069; // espesor de los paneles

export const SALAS = {
  [NATURAL]: { x0: -1.63, x1: 2.371, z0: -6.364, z1: -0.069 }, // 4,001 × 6,295
  [ACELERADA]: { x0: -3.424, x1: -0.068, z0: 0, z1: 2.008 }, // 3,356 × 2,008
  Antesala: { x0: 0, x1: 2.83, z0: 0, z1: 3.997 }, // 2,830 × 3,997, más el tramo de entrada
  Entrada: { x0: 0, x1: 1.802, z0: 3.997, z1: 5.628 }, // 1,802 × 1,631
};
const N = SALAS[NATURAL];
const A = SALAS[ACELERADA];

// Vano de cada puerta y posición de la bisagra. `giro` es el ángulo de apertura en radianes.
export const ALTO_PUERTA = 2.1;
export const PUERTAS = {
  natural: { camara: NATURAL, eje: 'x', a: 0.763, b: 1.632, fijo: -M / 2, bisagra: 'b', giro: 1.5 },
  acelerada: { camara: ACELERADA, eje: 'z', a: 0.297, b: 1.206, fijo: -M / 2, bisagra: 'a', giro: 1.5 },
  entrada: { camara: null, eje: 'x', a: 0.259, b: 1.168, fijo: 5.628 + M / 2, bisagra: 'a', giro: -1.5 },
};

// Paneles: [x0, x1, z0, z1]. Los vanos de puerta quedan abiertos; el dintel se agrega aparte.
export const MUROS = [
  [N.x0 - M, N.x1 + M, N.z0 - M, N.z0],
  [N.x0 - M, N.x0, N.z0, N.z1],
  [N.x1, N.x1 + M, N.z0, N.z1],
  [A.x0 - M, PUERTAS.natural.a, -M, 0],
  [PUERTAS.natural.b, 2.83 + M, -M, 0],
  [A.x0 - M, A.x0, 0, A.z1],
  [A.x0 - M, -M, A.z1, A.z1 + M],
  [-M, 0, 0, PUERTAS.acelerada.a],
  [-M, 0, PUERTAS.acelerada.b, 5.628],
  [2.83, 2.83 + M, 0, 3.997 + M],
  [1.802 + M, 2.83, 3.997, 3.997 + M],
  [1.802, 1.802 + M, 3.997, 5.628],
  [-M, PUERTAS.entrada.a, 5.628, 5.628 + M],
  [PUERTAS.entrada.b, 1.802 + M, 5.628, 5.628 + M],
];

// Tipos de rack (plano 1). `niveles` = altura de la cara superior de cada entrepaño.
const serie = (n, primero, paso) => Array.from({ length: n }, (_, i) => +(primero + i * paso).toFixed(3));
export const TIPOS_RACK = {
  estandar: { largo: 0.929, fondo: 0.309, alto: 2.008, niveles: serie(7, 0.178, 0.305) },
  ancho: { largo: 0.932, fondo: 0.404, alto: 2.008, niveles: serie(7, 0.178, 0.305) }, // racks 22 y 23
  rack27: { largo: 0.924, fondo: 0.594, alto: 2.014, niveles: serie(6, 0.141, 0.357) },
};

/** Fila de racks pegados. `frente` es la dirección hacia el pasillo: '+x', '-x', '+z' o '-z'. */
function fila(camara, numeros, x, z, frente, tipoDe = () => 'estandar') {
  const aLoLargoDeZ = frente.endsWith('x');
  return numeros.map((numero) => {
    const tipo = tipoDe(numero);
    const { largo, fondo } = TIPOS_RACK[tipo];
    const [dx, dz] = aLoLargoDeZ ? [fondo, largo] : [largo, fondo];
    const r = { camara, numero, tipo, frente, x0: x, x1: x + dx, z0: z, z1: z + dz };
    if (aLoLargoDeZ) z += dz; else x += dx;
    return r;
  });
}
const L = 0.929;
export const RACKS = [
  ...fila(NATURAL, [26, 25, 24, 23, 22, 21], N.x0, N.z0, '+x', (n) => (n === 22 || n === 23 ? 'ancho' : 'estandar')),
  ...fila(NATURAL, [6, 5, 4, 3, 2, 1], N.x1 - 0.309, N.z0 + 0.305, '-x'),
  ...fila(NATURAL, [27], N.x0 + 2.768, N.z0, '+z', () => 'rack27'),
  ...fila(NATURAL, [20, 19, 18], N.x0 + 1.029, N.z0 + 1.227, '-x'),
  ...fila(NATURAL, [15, 16, 17], N.x0 + 1.338, N.z0 + 1.227, '+x'),
  ...fila(NATURAL, [11, 12, 13, 14], N.x0 + 2.362, N.z0 + 1.227, '-x'),
  ...fila(NATURAL, [10, 9, 8, 7], N.x0 + 2.671, N.z0 + 1.227, '+x'),
  ...fila(ACELERADA, [2, 1], A.x0 + 1.068, A.z0, '+z'),
  ...fila(ACELERADA, [4, 3], A.x0 + 1.068, A.z1 - 0.309, '-z'),
];

// Láminas 11 y 12 de la presentación. La altura se midió sobre las capturas (D-4).
export const DATALOGGERS = {
  [NATURAL]: { x: N.x0 + 2.362, y: TIPOS_RACK.estandar.niveles[4], z: N.z0 + 1.227 + 2 * L, frente: '-x', punto: 'Punto 1. Rack C', entre: [12, 13] },
  [ACELERADA]: { x: A.x0 + 1.068 + L + 0.05, y: TIPOS_RACK.estandar.niveles[3], z: A.z1 - 0.309, frente: '-z', punto: 'Punto 2. Rack B', entre: [3, 4] },
};

export const CLIMATIZADORES = {
  [NATURAL]: { x0: N.x0 + 1.797, x1: N.x0 + 2.196, z0: N.z0 + 0.05, z1: N.z0 + 0.57, frente: '+z' },
  [ACELERADA]: { x0: A.x0 + 0.01, x1: A.x0 + 0.53, z0: 0.8, z1: 1.2, frente: '+x' },
};

export const ESCRITORIO = { x0: 0.05, x1: 0.58, z0: 3.24, z1: 3.94 };
export const LECTOR = { x: 1.42, y: 1.25, z: 5.628 + M }; // biométrico, fuera de la antesala
export const PULSADOR = { x: 1.42, y: 1.15, z: 5.628 }; // salida, por dentro

export function salaEn(x, z) {
  for (const [nombre, s] of Object.entries(SALAS)) {
    if (x >= s.x0 && x <= s.x1 && z >= s.z0 && z <= s.z1) return nombre === 'Entrada' ? 'Antesala' : nombre;
  }
  return 'Pasillo';
}
