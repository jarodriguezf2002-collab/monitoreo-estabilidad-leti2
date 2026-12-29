# Constitución del proyecto

Principios que toda especificación, plan y línea de código debe respetar. Si algo entra en conflicto con este documento, gana este documento.

1. **La especificación manda.** Nada se programa sin un requisito identificado (`RF-xx`, `RNF-xx`). El flujo es: `spec.md` → `plan.md` → `tareas.md` → código → prueba → `trazabilidad.md`. Un cambio de comportamiento empieza cambiando la especificación.
2. **Integridad de datos (ALCOA+, 21 CFR Parte 11, OMS TRS 1010 Anexo 2).** Todo registro es atribuible a una persona, con fecha y hora del servidor. La auditoría no se modifica ni se borra.
3. **Lo simulado nunca se confunde con lo real.** Cada lectura, acceso, puerta y alarma lleva su `origen` (`sensor` o `simulacion`). Los reportes lo indican.
4. **Autonomía.** La lógica vive en PostgreSQL y en un núcleo JavaScript portable. Debe funcionar igual en Supabase y en un servidor propio de Laboratorios Leti.
5. **Mínimo privilegio.** El navegador no escribe directo en la base. Toda escritura pasa por la API, que verifica la identidad de Microsoft Entra y el rol.
6. **Los secretos no van al repositorio.** Claves, secretos de Entra y direcciones de los canales de Teams se configuran como variables de entorno.
7. **Identidad visual.** Solo `#003DA5`, `#C8102E`, `#666666`, `#EDEDED` y `#FFFFFF`; el modo oscuro agrega los fondos `#121212` y `#1E1E1E`. El rojo se reserva para alarmas y para el logo. (Los objetos físicos de la escena 3D conservan su color real.)
