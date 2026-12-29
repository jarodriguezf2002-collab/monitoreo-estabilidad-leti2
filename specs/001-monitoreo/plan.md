# Plan técnico 001

## Arquitectura

```mermaid
flowchart LR
  D[Dataloggers] -->|INSERT en mediciones| BD[(PostgreSQL)]
  S[Biométrico y sensores magnéticos] -->|x-clave-dispositivo| API
  A[Aplicación Flutter] -->|sesión verificada con Entra| API
  G[Simulación 3D] -->|misma sesión, origen simulacion| API
  API --> BD
  R[Reloj: tick] --> API
  API -->|Flujo de Power Automate| T[Canales de Teams]
```

| Pieza | Dónde | Por qué |
|---|---|---|
| Reglas de alarma y escalamiento | Funciones SQL en `supabase/migrations/` | Todo es PostgreSQL: se cumplen igual desde Supabase, un servidor propio o el flujo actual que inserta en `mediciones`. |
| API | `supabase/functions/api/nucleo.js` | Un solo núcleo, sin dependencias de plataforma. `index.ts` lo publica en Supabase y `backend/servidor.mjs` en un servidor propio. |
| Aplicación | `lib/` (Flutter web) | Se mantiene la base existente y el inicio de sesión con Microsoft. |
| Simulación | `web/sim3d/` (three.js, incluido en el repositorio) | Funciona en el navegador, sin Unity ni descargas de terceros. |
| Reportes | `lib/reportes/` | PDF con el paquete `pdf`. El Excel se escribe en Open XML porque el paquete anterior no admite gráficas ni imágenes. |

## Decisiones

- **Tiempo real:** la aplicación consulta `/estado` cada 2 s y la simulación, además, avisa al momento (`postMessage`). Cumple RNF-01 sin exponer las tablas con Supabase Realtime.
- **Envío a Teams:** la API llama a un flujo de Power Automate, que envía el correo a cada canal. No exige secreto de Entra ni permiso `Mail.Send`. La dirección del flujo funciona como una clave: solo vive en los secretos del servidor.
- **Avisos fiables:** el aviso se guarda en `notificaciones` en la misma transacción que la alarma y luego se envía. Si el flujo no responde, se reintenta. «Enviada» significa que Power Automate la aceptó; la entrega final se ve en el historial del flujo.
- **Escalamiento:** lo dispara un reloj (`pg_cron` en Supabase, un temporizador en el servidor propio), no la pantalla. Funciona sin nadie conectado.
- **Demostración local:** PGlite (PostgreSQL embebido) ejecuta la misma migración SQL que producción.
- **Simulación en segundo plano:** vive en un marco fuera del árbol de Flutter para que siga transmitiendo al cambiar de pestaña.

## Estructura

```
lib/            estado.dart (sesión y datos) · api.dart · sesion_microsoft.dart · modelos.dart
  pantallas/    ingreso · marco · panel · simulacion · alarmas · accesos · parametros
  widgets/      grafica · comunes
  reportes/     datos_reporte · reporte_pdf · reporte_excel
web/sim3d/      plano.js (medidas) · fisica.js · escena.js · sim.js
supabase/       migrations/ (SQL) · functions/api/ (API)
backend/        servidor.mjs · base.mjs · test/
specs/          constitucion.md · 001-monitoreo/
```
