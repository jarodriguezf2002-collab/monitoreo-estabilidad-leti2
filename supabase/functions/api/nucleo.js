// Núcleo de la API. No depende de la plataforma: lo usan la Edge Function de
// Supabase (index.ts) y el servidor propio de Node (backend/servidor.mjs).

const ROLES_OPERAR = ['tecnico', 'supervisor', 'jefe', 'administrador'];
const ROLES_PARAMETROS = ['supervisor', 'jefe', 'administrador'];
const ROLES = ['lector', ...ROLES_OPERAR];
const GRUPOS = ['tecnicos', 'supervisores', 'jefes'];
const NOMBRE_GRUPO = { tecnicos: 'Técnicos', supervisores: 'Supervisores', jefes: 'Jefes' };
const MAX_INTENTOS = 5;

class ErrorApi extends Error {
  constructor(estado, mensaje) { super(mensaje); this.estado = estado; }
}
const exigir = (condicion, mensaje, estado = 400) => { if (!condicion) throw new ErrorApi(estado, mensaje); };
const texto = (v, max = 1000) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
const numero = (v, nombre) => { exigir(typeof v === 'number' && Number.isFinite(v), `${nombre} debe ser un número`); return v; };
const escapar = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
const hora = (f) => new Date(f).toLocaleString('es-VE', { timeZone: 'America/Caracas', dateStyle: 'short', timeStyle: 'medium' });

/**
 * @param {object} o
 * @param {typeof import('jose')} o.jose biblioteca de firmas, inyectada para no depender de dónde se instale
 * @param {(sql: string, params?: any[]) => Promise<any[]>} o.q  consulta que devuelve filas
 * @param {Record<string, string|undefined>} o.env
 * @param {typeof fetch} [o.fetch]
 * @param {boolean} [o.demo] permite ingresar sin Microsoft; solo lo activa el servidor local
 */
export function crearApi({ jose, q, env, fetch: pedir = globalThis.fetch, demo = false }) {
  const secreto = new TextEncoder().encode(env.SESION_SECRETO || '');
  if (secreto.length < 32) throw new Error('SESION_SECRETO debe tener al menos 32 caracteres');
  const claves = env.ENTRA_TENANT_ID
    ? jose.createRemoteJWKSet(new URL(`https://login.microsoftonline.com/${env.ENTRA_TENANT_ID}/discovery/v2.0/keys`))
    : null;

  const direcciones = {
    tecnicos: texto(env.TEAMS_TECNICOS).toLowerCase(),
    supervisores: texto(env.TEAMS_SUPERVISORES).toLowerCase(),
    jefes: texto(env.TEAMS_JEFES).toLowerCase(),
  };
  const flujo = texto(env.POWER_AUTOMATE_URL, 2000);
  const envioListo = flujo.startsWith('https://');

  function avisosConfiguracion() {
    const avisos = [];
    if (!envioListo) avisos.push('El envío por Power Automate no está configurado: las alarmas se registran, pero no se envían.');
    const faltan = GRUPOS.filter((g) => !direcciones[g]);
    if (faltan.length) avisos.push(`Falta la dirección de: ${faltan.map((g) => NOMBRE_GRUPO[g]).join(', ')}.`);
    for (let i = 0; i < GRUPOS.length; i++) {
      for (let j = i + 1; j < GRUPOS.length; j++) {
        if (direcciones[GRUPOS[i]] && direcciones[GRUPOS[i]] === direcciones[GRUPOS[j]]) {
          avisos.push(`${NOMBRE_GRUPO[GRUPOS[i]]} y ${NOMBRE_GRUPO[GRUPOS[j]]} tienen la misma dirección de Teams: ese nivel del escalamiento no avisa a nadie nuevo.`);
        }
      }
    }
    return avisos;
  }

  // ---------- Identidad ----------
  async function firmarSesion(u) {
    return new jose.SignJWT({ nombre: u.nombre, demo: u.demo || undefined })
      .setProtectedHeader({ alg: 'HS256' }).setSubject(u.correo).setIssuer('leti-estabilidad')
      .setIssuedAt().setExpirationTime('12h').sign(secreto);
  }

  async function iniciarSesion({ id_token, rol }) {
    if (demo && !id_token) {
      exigir(ROLES.includes(rol), 'Rol de demostración inválido');
      const u = { correo: `${rol}@demo.local`, nombre: `Demo ${rol}`, rol, demo: true };
      await q(`insert into public.usuarios_app (correo, nombre, rol) values ($1, $2, $3)
               on conflict (correo) do nothing`, [u.correo, u.nombre, rol]);
      return { token: await firmarSesion(u), ...u };
    }
    exigir(claves, 'Microsoft Entra no está configurado en el servidor', 503);
    let datos;
    try {
      ({ payload: datos } = await jose.jwtVerify(String(id_token), claves, {
        issuer: `https://login.microsoftonline.com/${env.ENTRA_TENANT_ID}/v2.0`,
        audience: env.ENTRA_CLIENT_ID,
      }));
    } catch {
      throw new ErrorApi(401, 'Microsoft no validó la sesión. Inicia sesión de nuevo.');
    }
    const correo = String(datos.preferred_username || datos.email || '').toLowerCase();
    exigir(correo, 'La cuenta de Microsoft no tiene correo', 403);
    const nombre = String(datos.name || correo);
    const admins = texto(env.ADMIN_CORREOS, 5000).toLowerCase().split(/[,;\s]+/);
    const [u] = await q(
      `insert into public.usuarios_app (correo, nombre, rol) values ($1, $2, $3)
       on conflict (correo) do update set nombre = excluded.nombre,
         rol = case when excluded.rol = 'administrador' then 'administrador' else public.usuarios_app.rol end
       returning correo, nombre, rol`,
      [correo, nombre, admins.includes(correo) ? 'administrador' : 'lector']);
    return { token: await firmarSesion(u), ...u };
  }

  async function identificar(req) {
    const disp = req.headers.get('x-clave-dispositivo');
    if (disp && env.CLAVE_DISPOSITIVO && disp === env.CLAVE_DISPOSITIVO) return { dispositivo: true, origen: 'sensor' };
    const token = (req.headers.get('authorization') || '').replace(/^Bearer /i, '');
    let datos;
    try {
      ({ payload: datos } = await jose.jwtVerify(token, secreto, { issuer: 'leti-estabilidad', algorithms: ['HS256'] }));
    } catch {
      throw new ErrorApi(401, 'Sesión vencida o inválida');
    }
    exigir(!datos.demo || demo, 'Sesión de demostración no permitida aquí', 401);
    const [u] = await q('select correo, nombre, rol from public.usuarios_app where correo = $1', [datos.sub]);
    exigir(u, 'Usuario no registrado', 401);
    return { ...u, etiqueta: `${u.nombre} (${u.correo})`, origen: 'simulacion' };
  }

  const auditar = (u, accion, entidad, anterior, nuevo, motivo) =>
    q(`insert into public.auditoria (usuario, accion, entidad, anterior, nuevo, motivo)
       values ($1, $2, $3, $4::text::jsonb, $5::text::jsonb, $6)`,
    [u.etiqueta, accion, entidad, JSON.stringify(anterior ?? null), JSON.stringify(nuevo ?? null), motivo ?? null]);

  // La simulación la controla una sola instancia; el turno vence a los 15 s sin actividad (RF-35).
  async function tomarSimulacion(u, instancia) {
    if (u.dispositivo) return;
    exigir(ROLES_OPERAR.includes(u.rol), 'Tu rol solo permite consultar', 403);
    const id = texto(instancia, 60);
    exigir(id, 'Falta el identificador de la simulación');
    const filas = await q(
      `insert into public.configuracion (clave, valor) values ('sim_control', json_build_object(
         'instancia', $1::text, 'nombre', $2::text, 'hasta', extract(epoch from now()) + 15)::text)
       on conflict (clave) do update set valor = excluded.valor
       where (public.configuracion.valor::json->>'instancia') = $1::text
          or (public.configuracion.valor::json->>'hasta')::double precision < extract(epoch from now())
       returning 1`, [id, u.nombre]);
    exigir(filas.length, 'Otra persona está controlando la simulación en este momento', 409);
  }

  // ---------- Notificaciones por Power Automate ----------
  // El flujo responde 202 al aceptar el mensaje; el resultado final queda en su historial de ejecuciones.
  async function enviarCorreo(destinos, asunto, html) {
    const r = await pedir(flujo, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ para: destinos.join(';'), asunto, html }),
      signal: AbortSignal.timeout(20000),
    });
    if (!r.ok) throw new Error(`Power Automate respondió ${r.status}: ${texto(await r.text(), 200)}`);
  }

  function redactar(n) {
    const unidad = n.variable === 'temperatura' ? '°C' : '% HR';
    const nombre = n.variable === 'temperatura' ? 'Temperatura' : 'Humedad';
    const sentido = n.direccion === 'arriba' ? 'POR ARRIBA' : 'POR DEBAJO';
    const marca = n.origen === 'simulacion' ? '[SIMULACIÓN] ' : '';
    const normal = n.tipo === 'normalizada';
    const asunto = normal
      ? `${marca}NORMALIZADO - ${n.camara}: ${nombre} volvió al rango`
      : `${marca}ALARMA nivel ${n.nivel} - ${n.camara}: ${nombre} ${sentido} del parámetro`;
    const filas = [
      ['Cámara', n.camara],
      ['Variable', nombre],
      ['Condición', `${sentido} del límite de ${n.limite} ${unidad}`],
      ['Valor al dispararse', `${n.valor_inicial.toFixed(1)} ${unidad}`],
      ['Valor más extremo', `${n.valor_extremo.toFixed(1)} ${unidad}`],
      ['Inicio', hora(n.abierta_en)],
      ...(normal ? [['Normalizada', hora(n.normalizada_en)]] : []),
      ['Causa probable', n.causa_probable],
    ];
    const pie = normal
      ? 'Falta registrar la observación de lo sucedido para cerrar la alarma.'
      : n.nivel < 3 ? 'Si nadie la atiende, se avisará al siguiente nivel.' : 'Último nivel de escalamiento.';
    const url = texto(env.URL_APLICACION);
    const html = `<div style="font-family:Segoe UI,Arial,sans-serif;color:#666666">
<h2 style="color:${normal ? '#003DA5' : '#C8102E'};margin:0 0 8px">${escapar(asunto)}</h2>
<table cellpadding="6" style="border-collapse:collapse">${filas.map(([a, b]) =>
    `<tr><td style="background:#EDEDED"><b>${escapar(a)}</b></td><td>${escapar(b)}</td></tr>`).join('')}</table>
<p>${pie}</p>${url ? `<p><a href="${escapar(url)}" style="color:#003DA5">Abrir la aplicación</a></p>` : ''}</div>`;
    return { asunto, html };
  }

  async function despachar() {
    const tomadas = await q(
      `update public.notificaciones set estado = 'enviando', intentos = intentos + 1, procesada_en = now()
       where id in (select id from public.notificaciones
                    where estado = 'pendiente' or (estado = 'enviando' and procesada_en < now() - interval '2 minutes')
                    order by id limit 20 for update skip locked)
       returning id, intentos`);
    for (const t of tomadas) {
      const [n] = await q(
        `select n.id, n.nivel, n.tipo, a.camara, a.variable, a.direccion, a.limite, a.valor_inicial, a.valor_extremo,
                a.abierta_en, a.normalizada_en, a.causa_probable, a.origen
         from public.notificaciones n join public.alarmas a on a.id = n.alarma_id where n.id = $1`, [t.id]);
      const grupos = GRUPOS.slice(0, n.nivel);
      const destinos = [...new Set(grupos.map((g) => direcciones[g]).filter(Boolean))];
      const faltan = grupos.filter((g) => !direcciones[g]).map((g) => NOMBRE_GRUPO[g]);
      const lista = grupos.map((g) => NOMBRE_GRUPO[g]).join(', ');
      let estado, detalle;
      if (n.origen === 'simulacion' && env.NOTIFICAR_SIMULACION !== 'si') {
        [estado, detalle] = ['no_enviada', `Simulación: se habría avisado a ${lista}`];
      } else if (!envioListo || !destinos.length) {
        [estado, detalle] = ['no_enviada', `Envío sin configurar. Correspondía avisar a ${lista}`];
      } else {
        try {
          const { asunto, html } = redactar(n);
          await enviarCorreo(destinos, asunto, html);
          [estado, detalle] = ['enviada', `Enviada a ${lista}${faltan.length ? `. Sin dirección: ${faltan.join(', ')}` : ''}`];
        } catch (e) {
          estado = t.intentos >= MAX_INTENTOS ? 'error' : 'pendiente';
          detalle = `Intento ${t.intentos}: ${texto(e.message, 300)}`;
        }
      }
      await q('update public.notificaciones set estado = $2, detalle = $3, procesada_en = now() where id = $1', [n.id, estado, detalle]);
    }
    return tomadas.length;
  }

  let enCurso = null;
  /** Escala alarmas vencidas y despacha avisos. Se ejecuta de forma periódica. */
  function tick() {
    enCurso ??= (async () => {
      const [{ escalar_alarmas: escaladas }] = await q('select public.escalar_alarmas()');
      const procesadas = await despachar();
      await q(`delete from public.lecturas where origen = 'simulacion' and not conservar and fecha < now() - interval '7 days'`);
      return { escaladas, procesadas };
    })().finally(() => { enCurso = null; });
    return enCurso;
  }

  // ---------- Consultas ----------
  const SQL_ALARMAS = `select a.*, coalesce((select json_agg(json_build_object('nivel', n.nivel, 'tipo', n.tipo,
      'estado', n.estado, 'detalle', n.detalle, 'fecha', n.creada_en) order by n.id)
      from public.notificaciones n where n.alarma_id = a.id), '[]'::json) as notificaciones from public.alarmas a`;

  const origenDe = (p) => (p.get('origen') === 'simulacion' ? 'simulacion' : 'sensor');
  const fechaDe = (v) => {
    if (!v) return null;
    const f = new Date(v);
    exigir(!Number.isNaN(f.getTime()), 'Fecha inválida');
    return f.toISOString();
  };
  const limiteDe = (p, def, max) => Math.min(Math.max(parseInt(p.get('limite') || def, 10) || def, 1), max);

  async function estado(origen) {
    const [parametros, ultimas, alarmas, puertas, [otros]] = [
      await q('select * from public.parametros order by camara desc'),
      await q(`select l.* from public.parametros p cross join lateral (
                 select * from public.lecturas where camara = p.camara and origen = $1 order by fecha desc, id desc limit 1) l`, [origen]),
      await q(`${SQL_ALARMAS} where a.origen = $1 and a.resuelta_en is null order by a.abierta_en desc limit 200`, [origen]),
      await q('select * from public.eventos_puerta where origen = $1 and cerrada_en is null', [origen]),
      await q(`select now() as ahora, public.presentes($1) as presentes,
                 (select coalesce(max(id), 0) from public.lecturas where origen = $1) as ultima_lectura,
                 (select valor::json from public.configuracion where clave = 'sim_control'
                    and (valor::json->>'hasta')::double precision > extract(epoch from now())) as control`, [origen]),
    ];
    return { ...otros, parametros, ultimas, alarmas, puertas, avisos: avisosConfiguracion() };
  }

  // ---------- Rutas ----------
  async function resolver(req, ruta, p) {
    const cuerpo = async () => {
      try { return (await req.json()) ?? {}; } catch { throw new ErrorApi(400, 'El cuerpo debe ser JSON'); }
    };
    const m = req.method;

    if (ruta === '/salud') return { ok: true, demo, entra: Boolean(claves) };
    if (ruta === '/sesion' && m === 'POST') return iniciarSesion(await cuerpo());
    if (ruta === '/tick' && m === 'POST') {
      exigir(env.CLAVE_TICK && req.headers.get('x-clave-tick') === env.CLAVE_TICK, 'Clave inválida', 401);
      return tick();
    }

    const u = await identificar(req);

    // Eventos de los sensores (dispositivo) o de la simulación (usuario con rol de operación).
    if (m === 'POST' && ruta === '/lecturas') {
      const c = await cuerpo();
      await tomarSimulacion(u, c.instancia);
      const t = numero(c.temperatura, 'temperatura');
      const h = numero(c.humedad, 'humedad');
      exigir(t > -50 && t < 150 && h >= 0 && h <= 100, 'Lectura fuera de lo físicamente posible');
      const [cam] = await q('select 1 from public.parametros where camara = $1', [texto(c.camara)]);
      exigir(cam, 'Cámara desconocida');
      const [r] = await q('select public.registrar_lectura($1, $2, $3, $4) as id', [texto(c.camara), t, h, u.origen]);
      await despachar();
      return r;
    }
    if (m === 'POST' && ruta === '/accesos') {
      const c = await cuerpo();
      await tomarSimulacion(u, c.instancia);
      exigir(['entrada', 'salida'].includes(c.tipo), 'tipo debe ser entrada o salida');
      const [per] = await q('select * from public.personal where credencial = $1 and origen = $2 and activo', [texto(c.credencial, 100), u.origen]);
      const [a] = await q(
        `insert into public.accesos (personal_id, nombre, tipo, origen) values ($1, $2, $3, $4) returning *`,
        [per?.id ?? null, per?.nombre ?? 'No reconocido', per ? c.tipo : 'denegado', u.origen]);
      return { permitido: Boolean(per), acceso: a };
    }
    if (m === 'POST' && ruta === '/puertas') {
      const c = await cuerpo();
      await tomarSimulacion(u, c.instancia);
      const camara = texto(c.camara);
      const [cam] = await q('select 1 from public.parametros where camara = $1', [camara]);
      exigir(cam, 'Cámara desconocida');
      exigir(typeof c.abierta === 'boolean', 'abierta debe ser true o false');
      const [e] = c.abierta
        ? await q(`insert into public.eventos_puerta (camara, presentes, origen) values ($1, public.presentes($2), $2)
                   on conflict do nothing returning *`, [camara, u.origen])
        : await q(`update public.eventos_puerta set cerrada_en = now()
                   where camara = $1 and origen = $2 and cerrada_en is null returning *`, [camara, u.origen]);
      return { evento: e ?? null };
    }
    exigir(!u.dispositivo, 'Ruta no disponible para dispositivos', 403);

    if (m === 'GET') {
      const origen = origenDe(p);
      const desde = fechaDe(p.get('desde'));
      const hasta = fechaDe(p.get('hasta'));
      const camara = texto(p.get('camara')) || null;
      const rango = (col) => `origen = $1 and ($2::timestamptz is null or ${col} >= $2::timestamptz)
        and ($3::timestamptz is null or ${col} < $3::timestamptz)`;
      switch (ruta) {
        case '/yo': return { correo: u.correo, nombre: u.nombre, rol: u.rol };
        case '/estado': return estado(origen);
        case '/lecturas':
          return q(`select * from public.lecturas where ${rango('fecha')} and ($4::text is null or camara = $4::text)
                    and id > $5::integer order by fecha desc, id desc limit $6::integer`,
          [origen, desde, hasta, camara, parseInt(p.get('despues') || '0', 10) || 0, limiteDe(p, 5000, 20000)]);
        case '/alarmas':
          return q(`${SQL_ALARMAS} where ${rango('a.abierta_en').replace('origen', 'a.origen')}
                    and ($4::text is null or a.camara = $4::text) order by a.abierta_en desc limit $5::integer`,
          [origen, desde, hasta, camara, limiteDe(p, 500, 5000)]);
        case '/accesos':
          return q(`select * from public.accesos where ${rango('fecha')} order by fecha desc, id desc limit $4::integer`,
            [origen, desde, hasta, limiteDe(p, 500, 5000)]);
        case '/puertas':
          return q(`select * from public.eventos_puerta where ${rango('abierta_en')} order by abierta_en desc, id desc limit $4::integer`,
            [origen, desde, hasta, limiteDe(p, 500, 5000)]);
        case '/personal': return q('select id, nombre, cargo, credencial, activo from public.personal where origen = $1 order by nombre', [origen]);
        case '/auditoria': return q('select * from public.auditoria order by id desc limit $1::integer', [limiteDe(p, 200, 2000)]);
        case '/configuracion':
          return Object.fromEntries((await q(`select * from public.configuracion where clave like 'minutos%'`)).map((f) => [f.clave, Number(f.valor)]));
        case '/usuarios':
          exigir(u.rol === 'administrador', 'Solo un administrador puede ver los usuarios', 403);
          return q('select * from public.usuarios_app order by nombre');
      }
    }

    // Una medición al azar por cámara, con el mismo flujo de alarmas que un sensor. Siempre queda como simulación.
    if (ruta === '/mediciones-aleatorias' && m === 'POST') {
      exigir(ROLES_OPERAR.includes(u.rol), 'Tu rol solo permite consultar', 403);
      // Hasta 1,5 veces la tolerancia: cerca de un tercio de los valores sale del rango.
      const azar = (nominal, tol) => Math.round((nominal + (Math.random() * 2 - 1) * tol * 1.5) * 10) / 10;
      const mediciones = [];
      for (const x of await q('select * from public.parametros order by camara desc')) {
        const t = azar(x.temp_nominal, x.temp_tol);
        const h = Math.min(100, Math.max(0, azar(x.hum_nominal, x.hum_tol)));
        const [{ id }] = await q("select public.registrar_lectura($1, $2, $3, 'simulacion') as id", [x.camara, t, h]);
        const [l] = await q('update public.lecturas set conservar = true where id = $1 returning *', [id]);
        mediciones.push(l);
      }
      await auditar(u, 'generar mediciones', 'simulación', null, { ids: mediciones.map((l) => l.id) });
      await despachar();
      return { mediciones };
    }

    const accion = ruta.match(/^\/alarmas\/(\d+)\/(atender|resolver)$/);
    if (accion && m === 'POST') {
      exigir(ROLES_OPERAR.includes(u.rol), 'Tu rol solo permite consultar', 403);
      const id = Number(accion[1]);
      const [a] = await q('select * from public.alarmas where id = $1', [id]);
      exigir(a, 'La alarma no existe', 404);
      if (accion[2] === 'atender') {
        const [r] = await q(`update public.alarmas set atendida_por = $2, atendida_en = now()
                             where id = $1 and atendida_en is null and resuelta_en is null returning *`, [id, u.etiqueta]);
        exigir(r, `Ya la atendió ${a.atendida_por ?? a.resuelta_por}`, 409);
        await auditar(u, 'atender', `alarma ${id}`, null, { atendida_en: r.atendida_en });
        return r;
      }
      const observacion = texto((await cuerpo()).observacion, 2000);
      exigir(observacion.length >= 10, 'Escribe una observación de al menos 10 caracteres');
      exigir(a.normalizada_en, 'La variable sigue fuera de rango. Se podrá cerrar cuando se normalice.', 409);
      const [r] = await q(
        `update public.alarmas set resuelta_por = $2, resuelta_en = now(), observacion = $3,
           atendida_por = coalesce(atendida_por, $2), atendida_en = coalesce(atendida_en, now())
         where id = $1 and resuelta_en is null returning *`, [id, u.etiqueta, observacion]);
      exigir(r, `Ya la cerró ${a.resuelta_por}`, 409);
      await auditar(u, 'resolver', `alarma ${id}`, null, { observacion });
      return r;
    }

    if (ruta.startsWith('/parametros/') && m === 'PUT') {
      exigir(ROLES_PARAMETROS.includes(u.rol), 'Solo supervisores, jefes y administradores pueden cambiar parámetros', 403);
      const camara = decodeURIComponent(ruta.slice('/parametros/'.length));
      const c = await cuerpo();
      const v = ['temp_nominal', 'temp_tol', 'hum_nominal', 'hum_tol'].map((k) => numero(c[k], k));
      exigir(v[1] > 0 && v[3] > 0, 'La tolerancia debe ser mayor que cero');
      exigir(v[0] >= -30 && v[0] <= 80 && v[2] - v[3] >= 0 && v[2] + v[3] <= 100, 'Valores fuera de lo físicamente razonable');
      const motivo = texto(c.motivo);
      exigir(motivo.length >= 5, 'Indica el motivo del cambio');
      const [antes] = await q('select * from public.parametros where camara = $1', [camara]);
      exigir(antes, 'Cámara desconocida', 404);
      // El cambio y su auditoría van en una sola sentencia: o quedan ambos o ninguno.
      const [r] = await q(
        `with n as (update public.parametros set temp_nominal = $2::double precision, temp_tol = $3::double precision,
             hum_nominal = $4::double precision, hum_tol = $5::double precision, actualizado_por = $6::text, actualizado_en = now()
           where camara = $1::text returning *),
         au as (insert into public.auditoria (usuario, accion, entidad, anterior, nuevo, motivo)
           select $6::text, 'cambiar parámetros', n.camara, $7::text::jsonb, to_jsonb(n), $8::text from n returning 1)
         select n.* from n, au`,
        [camara, ...v, u.etiqueta, JSON.stringify(antes), motivo]);
      return r;
    }

    if (ruta === '/configuracion' && m === 'PUT') {
      exigir(ROLES_PARAMETROS.includes(u.rol), 'Tu rol no permite cambiar la configuración', 403);
      const c = await cuerpo();
      for (const k of ['minutos_escalamiento', 'minutos_escalamiento_sim']) {
        if (c[k] === undefined) continue;
        const v = numero(c[k], k);
        exigir(v >= 0.1 && v <= 240, 'Los minutos deben estar entre 0,1 y 240');
        const [antes] = await q('select valor from public.configuracion where clave = $1', [k]);
        if (Number(antes?.valor) === v) continue;
        await q('update public.configuracion set valor = $2 where clave = $1', [k, String(v)]);
        await auditar(u, 'cambiar configuración', k, antes?.valor, v);
      }
      return { ok: true };
    }

    if (ruta === '/personal' && m === 'POST') {
      exigir(ROLES_PARAMETROS.includes(u.rol), 'Tu rol no permite registrar personal', 403);
      const c = await cuerpo();
      const [nombre, cargo, cred] = [texto(c.nombre, 120), texto(c.cargo, 120), texto(c.credencial, 100)];
      exigir(nombre && cred, 'Nombre e identificador del lector son obligatorios');
      const [r] = await q(`insert into public.personal (nombre, cargo, credencial, origen) values ($1, $2, $3, $4)
                           on conflict do nothing returning *`, [nombre, cargo, cred, c.origen === 'sensor' ? 'sensor' : 'simulacion']);
      exigir(r, 'Ese identificador ya está registrado', 409);
      await auditar(u, 'registrar personal', nombre, null, r);
      return r;
    }

    if (ruta === '/usuarios' && m === 'PUT') {
      exigir(u.rol === 'administrador', 'Solo un administrador puede asignar roles', 403);
      const c = await cuerpo();
      const correo = texto(c.correo, 200).toLowerCase();
      exigir(/^\S+@\S+$/.test(correo) && ROLES.includes(c.rol), 'Correo o rol inválido');
      exigir(correo !== u.correo, 'No puedes cambiar tu propio rol');
      const [antes] = await q('select rol from public.usuarios_app where correo = $1', [correo]);
      const [r] = await q(`insert into public.usuarios_app (correo, rol) values ($1, $2)
                           on conflict (correo) do update set rol = excluded.rol returning *`, [correo, c.rol]);
      await auditar(u, 'asignar rol', correo, antes?.rol, c.rol);
      return r;
    }

    // Verifica credenciales y direcciones sin esperar una alarma real.
    if (ruta === '/prueba-notificacion' && m === 'POST') {
      exigir(u.rol === 'administrador', 'Solo un administrador puede enviar pruebas', 403);
      const { grupo } = await cuerpo();
      exigir(GRUPOS.includes(grupo) && direcciones[grupo], 'Ese grupo no tiene dirección configurada');
      exigir(envioListo, 'El envío por Power Automate no está configurado', 503);
      try {
        await enviarCorreo([direcciones[grupo]], 'PRUEBA - Monitoreo de Estabilidad Grupo Leti',
          `<p>Prueba solicitada por ${escapar(u.etiqueta)}. No requiere acción.</p>`);
      } catch (e) { throw new ErrorApi(502, e.message); }
      await auditar(u, 'probar notificación', grupo);
      return { ok: true };
    }

    throw new ErrorApi(404, 'Ruta no encontrada');
  }

  const permitidos = texto(env.ORIGENES_PERMITIDOS, 5000).split(/[,\s]+/).filter(Boolean);
  function cors(req) {
    const o = req.headers.get('origin');
    return o && permitidos.includes(o) ? {
      'Access-Control-Allow-Origin': o, Vary: 'Origin',
      'Access-Control-Allow-Headers': 'authorization, content-type, apikey',
      'Access-Control-Allow-Methods': 'GET, POST, PUT, OPTIONS',
    } : {};
  }

  /** Atiende una petición. `prefijo` es la parte de la ruta anterior a la API. */
  async function manejar(req, prefijo = '/api') {
    const cab = { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...cors(req) };
    if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cab });
    const url = new URL(req.url);
    const ruta = url.pathname.slice(url.pathname.indexOf(prefijo) + prefijo.length).replace(/\/$/, '') || '/salud';
    try {
      return new Response(JSON.stringify(await resolver(req, ruta, url.searchParams)), { headers: cab });
    } catch (e) {
      const conocido = e instanceof ErrorApi;
      if (!conocido) console.error(e);
      return new Response(JSON.stringify({ error: conocido ? e.message : 'Error interno del servidor' }),
        { status: conocido ? e.estado : 500, headers: cab });
    }
  }

  return { manejar, tick, avisosConfiguracion };
}
