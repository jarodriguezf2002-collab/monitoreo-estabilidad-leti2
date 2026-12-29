# Modelo de datos (SQL)

Toda la información vive en **PostgreSQL**. El único origen del esquema es el script SQL [`supabase/migrations/20261229000000_alarmas_accesos.sql`](../../supabase/migrations/20261229000000_alarmas_accesos.sql), que se puede ejecutar más de una vez y no modifica ni borra las mediciones existentes.

```mermaid
erDiagram
  mediciones ||--o| lecturas : "disparador"
  parametros ||--o{ lecturas : "límites vigentes"
  parametros ||--o{ alarmas : ""
  parametros ||--o{ eventos_puerta : ""
  eventos_puerta |o--o{ alarmas : "causa probable"
  alarmas ||--o{ notificaciones : ""
  personal |o--o{ accesos : ""
```

| Tabla | Contenido | Requisitos |
|---|---|---|
| `mediciones` | La que ya existía. Sigue recibiendo los datos de los dataloggers. | RNF-05 |
| `parametros` | Nominal y tolerancia de temperatura y humedad por cámara. | RF-01, 02 |
| `lecturas` | Cada medición con los límites que regían en ese momento y su origen. Las de la simulación 3D se borran a los 7 días; las generadas con el botón (`conservar`) no. | RF-04 |
| `alarmas` | Variable, dirección, límite, valor extremo, nivel, quién atendió, quién cerró y su observación. | RF-10 a 15, 22 |
| `notificaciones` | Cola y constancia de cada aviso, con su resultado. | RF-17 |
| `personal` | Nombre, cargo e identificador en el lector. Sin huellas. | RF-20, 23 |
| `accesos` | Entradas, salidas e intentos denegados. | RF-20 |
| `eventos_puerta` | Apertura y cierre por cámara, y quién estaba en la antesala. | RF-21 |
| `usuarios_app` | Correo de Microsoft y rol. | RF-02 |
| `configuracion` | Minutos de escalamiento y turno de control de la simulación. | RF-12, 35 |
| `auditoria` | Quién cambió qué, cuándo y por qué. Un disparador impide modificarla o borrarla. | RF-03 |

## Reglas que garantiza la base

| Regla | Cómo |
|---|---|
| Una sola alarma activa por cámara y variable | Índice único parcial `alarma_activa_unica` |
| Una sola apertura en curso por puerta | Índice único parcial `puerta_abierta_unica` |
| No se cierra una alarma sin observación | `check` de 10 caracteres mínimos |
| Una alarma nunca impide guardar una medición | `al_insertar_medicion()` captura cualquier error |
| La clave pública no lee ni escribe estas tablas | RLS activado sin políticas y permisos revocados |

## Funciones

- `registrar_lectura(cámara, temperatura, humedad, origen, …)`: guarda, compara y abre o normaliza alarmas.
- `escalar_alarmas()`: sube de nivel las que nadie atendió a tiempo.
- `presentes(origen)`: personas cuya última marca en 12 h es de entrada.

## Consultas útiles

```sql
-- Alarmas del último mes con su causa y su resolución
select abierta_en at time zone 'America/Caracas' as inicio, camara, variable, direccion,
       valor_extremo, causa_probable, resuelta_por, observacion
from alarmas where origen = 'sensor' and abierta_en > now() - interval '1 month'
order by abierta_en desc;

-- Tiempo medio de respuesta por cámara
select camara, avg(atendida_en - abierta_en) as respuesta
from alarmas where origen = 'sensor' and atendida_en is not null group by camara;

-- Avisos que no salieron
select * from notificaciones where estado in ('error', 'no_enviada') order by id desc;
```
