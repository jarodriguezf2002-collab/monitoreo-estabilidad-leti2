# Contrato de la API

Base: `/api` en el servidor propio, `https://<proyecto>.supabase.co/functions/v1/api` en Supabase. Todo es JSON y las horas van en UTC (ISO 8601). Los errores responden `{"error": "mensaje"}` con su código HTTP.

**Autenticación**

| Quién | Cabecera |
|---|---|
| Persona | `Authorization: Bearer <token de /sesion>` (12 h) |
| Sensor físico | `x-clave-dispositivo: <CLAVE_DISPOSITIVO>` |
| Reloj | `x-clave-tick: <CLAVE_TICK>` |

## Sensores

El origen lo decide la credencial: un dispositivo siempre escribe como `sensor` y una persona siempre como `simulacion`. Nadie puede hacer pasar un dato simulado por real.

| Ruta | Cuerpo | Respuesta |
|---|---|---|
| `POST /lecturas` | `{"camara":"Cámara Natural","temperatura":30.1,"humedad":74.8}` | `{"id":123}` |
| `POST /accesos` | `{"credencial":"0042","tipo":"entrada"}` (o `salida`) | `{"permitido":true,"acceso":{…}}` |
| `POST /puertas` | `{"camara":"Cámara Acelerada","abierta":true}` | `{"evento":{…}}`, o `null` si no hubo cambio |

Los dataloggers actuales no necesitan usar `/lecturas`: basta con que sigan insertando en `mediciones`.

```bash
curl -X POST "$API/puertas" -H "x-clave-dispositivo: $CLAVE" -H "Content-Type: application/json" \
  -d '{"camara":"Cámara Natural","abierta":true}'
```

## Aplicación

| Ruta | Rol | Notas |
|---|---|---|
| `GET /salud` | Público | `{ok, demo, entra}` |
| `POST /sesion` | Público | `{"id_token":"…"}` de Microsoft. Devuelve token y rol. |
| `GET /yo`, `/estado` | Todos | `/estado` trae parámetros, últimas lecturas, alarmas abiertas, puertas abiertas y avisos de configuración |
| `GET /lecturas`, `/alarmas`, `/accesos`, `/puertas` | Todos | Filtros `origen`, `desde`, `hasta`, `limite`. `/lecturas` y `/alarmas` admiten `camara`; `/lecturas`, también `despues` (id) |
| `GET /personal`, `/auditoria`, `/configuracion` | Todos | |
| `POST /alarmas/:id/atender` | Técnico o más | 409 si ya la atendió alguien |
| `POST /alarmas/:id/resolver` | Técnico o más | `{"observacion":"…"}`, 10 caracteres o más. 409 si sigue fuera de rango |
| `PUT /parametros/:camara` | Supervisor o más | `{temp_nominal, temp_tol, hum_nominal, hum_tol, motivo}` |
| `PUT /configuracion` | Supervisor o más | `{minutos_escalamiento, minutos_escalamiento_sim}`, de 0,1 a 240 |
| `POST /personal` | Supervisor o más | `{nombre, cargo, credencial, origen}` |
| `GET`, `PUT /usuarios` | Administrador | `{correo, rol}` |
| `POST /prueba-notificacion` | Administrador | `{"grupo":"tecnicos"}`. Envía un mensaje real |
| `POST /mediciones-aleatorias` | Técnico o más | Sin cuerpo. Crea una medición por cámara, siempre con origen `simulacion`. Devuelve `{"mediciones":[…]}` |
| `POST /tick` | Reloj | Escala alarmas y despacha avisos |
