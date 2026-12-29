# Matriz de trazabilidad

**A** = prueba automática. **N** = comprobado a mano en el navegador con la demostración local el 2026-12-29. **P** = pendiente.

| Requisito | Código | Verificación |
|---|---|---|
| RF-01 | migración SQL, `modelos.dart` | A `api.test.mjs`, `reportes_test.dart` |
| RF-02, 03, 04 | `nucleo.js` (`PUT /parametros`), `pantallas/parametros.dart` | A `api.test.mjs` · N edición y restauración |
| RF-10, 11 | `registrar_lectura()`, `modelos.dart` | A `api.test.mjs`, `reportes_test.dart` · N por arriba y por debajo |
| RF-12 | `escalar_alarmas()` | A con 10 y 20 min · N niveles 1, 2 y 3 |
| RF-13, 14, 15 | `nucleo.js` (`/alarmas/:id`), `pantallas/alarmas.dart` | A `api.test.mjs` · N atender, normalizar y cerrar con observación |
| RF-16 | `nucleo.js` (`enviarCorreo`) | A con un flujo simulado · **P envío real** |
| RF-17, 18 | `nucleo.js` (`despachar`) | A `api.test.mjs` |
| RF-20, 21, 22 | `nucleo.js`, `registrar_lectura()`, `pantallas/accesos.dart` | A `api.test.mjs` · N con la simulación · **P equipos físicos** |
| RF-23 | tabla `personal` | Revisión del esquema: no existe campo para huellas |
| RF-30, 31, 32 | `plano.js`, `escena.js` | A `sim3d.test.mjs` · N recorrido |
| RF-33 | `fisica.js` | A `sim3d.test.mjs` · N puerta abierta y falla del climatizador |
| RF-34, 35 | `sim.js`, `nucleo.js` | A `api.test.mjs` · N evento visible en la aplicación |
| RF-40, 41 | `lib/reportes/` | A `reportes_test.dart` · N revisión visual y apertura en Microsoft Excel |
| RF-42, 43 | `pantallas/ingreso.dart`, `marco.dart`, `panel.dart` | N ingreso con una cuenta real de Microsoft el 2026-12-29, en la aplicación local |
| RF-44 | `config.dart` (`Tono`), `sim3d/index.html` | N |
| RF-45 | `nucleo.js` (`/mediciones-aleatorias`), `pantallas/panel.dart` | A `api.test.mjs` · N |
| RNF-01 | `estado.dart` | Diseño: consulta cada 2 s. Sin medición formal |
| RNF-02 | `estado.dart` (`_cargarPublicas`) | **P** requiere una cuenta real de Microsoft |
| RNF-03 | migración SQL | Revisión del script · **P** confirmar en Supabase al publicar |
| RNF-04 | `modelos.dart` | A `reportes_test.dart` |
| RNF-05 | `al_insertar_medicion()` | A `api.test.mjs` |

La función de Supabase se comprobó con Deno en local (tipos, arranque, `/salud` y rechazo sin sesión), no en Supabase.

## Cómo repetir las pruebas

```
cd backend && npm install && npm test
flutter test
```
