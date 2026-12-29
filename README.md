# Monitoreo de Estabilidad - Grupo Leti

Temperatura, humedad, accesos y alarmas de las cámaras de estabilidad Natural y Acelerada, con una simulación 3D conectada en tiempo real.

## Probarlo en un equipo

Con Node.js 22 o superior, abre `iniciar-demo.cmd`. Entra en <http://localhost:8080> y elige un rol. No pide cuenta de Microsoft y solo es visible desde ese equipo. Las alarmas simuladas no se envían a Teams; los botones de prueba de **Parámetros** sí, si `backend/.env` tiene `POWER_AUTOMATE_URL`.

Para ver datos al instante: **Panel → Generar mediciones** crea una medición aleatoria en cada cámara, marcada como simulación.

Un recorrido de dos minutos:

1. **Parámetros → Cambiar tiempos:** baja el de la simulación a 0,5 min.
2. **Simulación 3D:** acércate al lector, pulsa `E` y elige quién entra.
3. Abre una cámara con `E` y pon la velocidad en ×5. Temperatura y humedad empiezan a caer.
4. **Alarmas:** verás si está por arriba o por debajo, la puerta que la causó y cómo sube de nivel.
5. Pulsa **Atender**, cierra la puerta en la simulación y registra la observación.
6. **Panel:** exporta el reporte en Excel o PDF.

Controles: ratón para mirar, `WASD` o flechas para caminar, `E` para usar, `Esc` para soltar el ratón.

## Documentación

El proyecto sigue desarrollo guiado por especificaciones (SDD): primero cambia la especificación, luego el código.

| Documento | Contenido |
|---|---|
| [constitucion.md](specs/constitucion.md) | Principios que no se negocian |
| [spec.md](specs/001-monitoreo/spec.md) | Requisitos y decisiones |
| [plan.md](specs/001-monitoreo/plan.md) | Arquitectura |
| [modelo-de-datos.md](specs/001-monitoreo/modelo-de-datos.md) | Base de datos SQL |
| [contrato-api.md](specs/001-monitoreo/contrato-api.md) | API, incluida la conexión de sensores |
| [tareas.md](specs/001-monitoreo/tareas.md) | Hecho y pendiente |
| [trazabilidad.md](specs/001-monitoreo/trazabilidad.md) | Requisito, código y prueba |
| [despliegue.md](docs/despliegue.md) | Publicación en producción |

## Desarrollo

```
flutter pub get
flutter test
flutter build web --release --no-web-resources-cdn
cd backend && npm install && npm test
```

Los secretos y las direcciones de Teams van en `backend/.env`, nunca en el repositorio.