# Especificación 001 — Monitoreo, alarmas escaladas y gemelo 3D

| | |
|---|---|
| Estado | Implementada; pendiente validación en planta |
| Fecha | 2026-12-29 |
| Fuentes | Anteproyecto (Word), "Octavo Avance. Semana 9" (PowerPoint), planos "Cámara de estabilidad + racks" 1 y 2, solicitud del 2026-12-29 |

## 1. Problema

Las dos cámaras de estabilidad se supervisan con una plataforma externa que solo avisa por correo. Una desviación fuera de horario puede pasar horas sin atención, y cuando se detecta no queda claro **por qué** ocurrió ni **quién** la resolvió.

## 2. Historias de usuario

- **HU-1 (técnico):** recibo primero el aviso de una desviación, sé si es por arriba o por debajo y la marco como atendida.
- **HU-2 (supervisor / jefe):** me entero solo si nadie atendió a tiempo.
- **HU-3 (quien resuelve):** dejo escrita la observación de qué sucedió.
- **HU-4 (calidad):** veo si la desviación coincide con una puerta abierta y quién estaba en la antesala.
- **HU-5 (supervisor):** ajusto los parámetros estables y queda registro de quién, cuándo y por qué.
- **HU-6 (cualquier usuario):** recorro las cámaras en 3D y lo que ocurre ahí se refleja en la aplicación.
- **HU-7 (calidad):** exporto reportes PDF y Excel presentables, con logo y gráficas.

## 3. Requisitos funcionales

### Parámetros
| ID | Requisito |
|---|---|
| RF-01 | Parámetros originales: Natural 30 °C ± 2 y 75 % ± 5; Acelerada 40 °C ± 2 y 75 % ± 5 (lámina 3). Los extremos del rango se consideran **dentro** de parámetro. |
| RF-02 | Un supervisor, jefe o administrador puede editar nominal y tolerancia por cámara, con motivo obligatorio, y restaurar los originales. |
| RF-03 | Cada cambio queda en una auditoría inalterable con valor anterior, valor nuevo, usuario, fecha y motivo. |
| RF-04 | Cada lectura guarda los límites vigentes en ese momento; cambiar un parámetro no reinterpreta el pasado. |

### Alarmas
| ID | Requisito |
|---|---|
| RF-10 | Una lectura fuera de rango abre **una** alarma por cámara y variable. Mientras siga fuera no se crean duplicadas; se guarda el valor más extremo. |
| RF-11 | Cada alarma indica dirección: **por arriba** o **por debajo** del parámetro, con el límite violado. Se muestra en pantalla, notificación y reportes. |
| RF-12 | Escalamiento: al abrir → Técnicos; 10 min sin atender → Técnicos y Supervisores; 10 min más sin atender → Técnicos, Supervisores y Jefes. |
| RF-13 | «Atender» detiene el escalamiento y registra quién y cuándo. |
| RF-14 | Cuando la variable vuelve a rango, el escalamiento se detiene y se avisa «parámetro normalizado» a los mismos grupos ya notificados. |
| RF-15 | Para cerrar una alarma es obligatoria la **observación** (mínimo 10 caracteres) de la persona que la solventó. No se puede cerrar mientras el valor siga fuera de rango. |
| RF-16 | El envío usa un flujo de **Power Automate** (Power Platform): la API le entrega destinatarios, asunto y mensaje, y el flujo envía el correo a cada canal de Teams con la cuenta de Leti. |
| RF-17 | Todo envío queda registrado con su resultado. Si falla, se reintenta hasta 5 veces. Sin credenciales se marca «no enviada», nunca «enviada». |
| RF-18 | Las alarmas simuladas no se envían a los canales reales salvo que se active expresamente. |

### Accesos y puertas
| ID | Requisito |
|---|---|
| RF-20 | Un sensor biométrico en la entrada de la **antesala** identifica a quien ingresa. Los intentos no reconocidos quedan como «denegado». |
| RF-21 | La puerta de cada cámara tiene un sensor magnético **independiente** que registra apertura, cierre y duración. |
| RF-22 | Al abrirse una alarma se busca una apertura de esa cámara en los 15 min previos (o aún abierta) y se anota como causa probable, con las personas presentes en la antesala. |
| RF-23 | No se almacenan huellas ni plantillas biométricas; solo el identificador que entrega el lector. |

### Simulación 3D
| ID | Requisito |
|---|---|
| RF-30 | Recorrido en primera persona en el navegador, sin Unity, con la antesala y ambas cámaras según las medidas del plano. |
| RF-31 | Los 27 racks de la Natural y los 4 de la Acelerada, con sus medidas y numeración, y cestas con medicamentos. |
| RF-32 | Dataloggers en los puntos de las láminas 11 y 12, mostrando la lectura en vivo. |
| RF-33 | Al abrir una puerta cambian temperatura y humedad por intercambio con la antesala. También se puede forzar una falla del climatizador. |
| RF-34 | Accesos, puertas y lecturas de la simulación llegan a la aplicación en tiempo real y siguen el mismo flujo de alarmas. |
| RF-35 | Solo una persona controla la simulación a la vez. |

### Reportes e interfaz
| ID | Requisito |
|---|---|
| RF-40 | PDF con logo, resumen ejecutivo, gráficas con banda de parámetros, alarmas con observación y firmas. Ninguna gráfica se parte entre páginas. |
| RF-41 | Excel con logo y **gráficas nativas** editables, mediciones, alarmas y accesos. |
| RF-42 | Logo de Grupo Leti en la página de ingreso, la principal y los reportes. |
| RF-43 | Se conservan filtros por cámara, fecha y tipo de evento, e inicio de sesión con Microsoft. |
| RF-44 | Modo oscuro opcional en toda la aplicación y en los paneles de la simulación. La elección se recuerda. Los reportes salen siempre en claro. |
| RF-45 | Un botón del panel registra una medición aleatoria en cada cámara, para ver el sistema en funcionamiento. Siguen el flujo completo de alarmas, se guardan como «simulación» y no se borran. Requiere rol de Técnico o superior y queda en la auditoría. |

## 4. Requisitos no funcionales

| ID | Requisito |
|---|---|
| RNF-01 | La pantalla refleja un evento en 3 segundos o menos. |
| RNF-02 | Si la API nueva no está desplegada, el panel sigue mostrando las mediciones como hoy. |
| RNF-03 | Las tablas nuevas no son accesibles con la clave pública de Supabase. |
| RNF-04 | Las horas se guardan en UTC y se muestran en hora de Venezuela (UTC-4). |
| RNF-05 | Un error del módulo de alarmas nunca impide guardar una medición. |

## 5. Decisiones tomadas y supuestos por confirmar

| # | Tema | Decisión |
|---|---|---|
| D-1 | Direcciones de Teams | Cada grupo tiene la suya, confirmadas por el usuario el 2026-12-29. Si dos coinciden, la aplicación lo advierte y no envía el mensaje dos veces. |
| D-2 | Alarma que se normaliza sola | Deja de escalar, pero queda pendiente hasta que alguien escriba la observación. |
| D-3 | Altura de antesala y Acelerada | El plano solo acota la altura de la Natural (2,959 m). Se usa la misma en las tres. |
| D-4 | Altura de los dataloggers | Las láminas no la acotan. Se midió sobre las capturas: 5.º entrepaño en la Natural (1,40 m) y 4.º en la Acelerada (1,09 m). |
| D-5 | Condición de la antesala | 24 °C y 55 % HR, supuesto para la simulación. |
| D-6 | Tema oscuro | Se conserva a petición del usuario, con los fondos originales (`#121212` y `#1E1E1E`). El rojo corporativo no se lee como texto sobre ellos: las alertas van en blanco sobre rojo. |
| D-7 | Verde de «Normal» y «Exportar Excel» | Sustituido por azul: el verde no pertenece a la paleta. |
| D-8 | Horas del panel original | Mostraba las horas 4 h adelantadas (interpretaba UTC como hora local). Ahora se muestran en hora de Venezuela, también las antiguas. |

## 6. Fuera de alcance

Conexión física del lector biométrico y de los sensores magnéticos (la API ya los recibe), notificaciones push móviles, reglas de mantenimiento predictivo y migración al servidor privado.
