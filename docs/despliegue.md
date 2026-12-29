# Despliegue

Orden recomendado: Power Automate, base de datos, API, reloj, aplicación, prueba. Hazlo primero con una copia de la base si es posible.

## 1. Power Automate y Microsoft

En **make.powerautomate.com**, crea un flujo de nube automatizado:

1. **Desencadenador:** *Solicitud → Cuando se recibe una solicitud HTTP* (requiere licencia premium), con «Cualquiera» en quién puede desencadenarlo. Los avisos salen de un servidor, sin una persona con sesión iniciada.
2. **Acción:** *Office 365 Outlook → Enviar correo electrónico (V2)*, con importancia alta y estas expresiones:
   - Para: `join(intersection(split(triggerBody()?['para'],';'),createArray('TÉCNICOS','SUPERVISORES','JEFES')),';')`, con la dirección de cada canal en lugar de los nombres. Así el flujo no puede escribir a nadie más.
   - Asunto: `triggerBody()?['asunto']`
   - Cuerpo: `triggerBody()?['html']`
3. Guarda y copia la dirección del desencadenador en `POWER_AUTOMATE_URL`. **Es secreta:** quien la tenga puede enviar mensajes a esos canales. Si cambia la dirección de un canal, hay que cambiarla también en el flujo.

El flujo envía con la cuenta de quien lo crea. Conviene un copropietario: si esa cuenta se desactiva, las alarmas dejan de salir.

En **Teams**, en la configuración avanzada de la dirección de correo de cada canal, permite ese remitente.

Para el inicio de sesión, en el registro de la aplicación en Entra confirma la dirección publicada y, para probar en un equipo, `http://localhost:8080/`.

## 2. Base de datos

En **Supabase → SQL Editor**, ejecuta completo `supabase/migrations/20261229000000_alarmas_accesos.sql`. En un PostgreSQL propio (15 o superior) sirve el mismo archivo con `psql -f`.

## 3. API

### Opción A: Supabase

Copia `backend/.env.example` como `backend/.env.produccion` y complétalo (`git` lo ignora). Para las claves aleatorias:

```powershell
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

```powershell
npx supabase login
npx supabase link --project-ref vzmnlkqdwuaiauznlijz
npx supabase secrets set --env-file backend/.env.produccion
npx supabase functions deploy api --no-verify-jwt
```

Supabase rechaza los secretos cuyo nombre empieza por `SUPABASE_`; quita esas dos líneas del archivo. `--no-verify-jwt` es necesario porque la identidad la verifica la propia API contra Microsoft Entra.

**Reloj del escalamiento.** Activa las extensiones `pg_cron` y `pg_net`, guarda la clave en Vault con el mismo valor de `CLAVE_TICK` y programa la llamada cada minuto:

```sql
select vault.create_secret('VALOR_DE_CLAVE_TICK', 'clave_tick');

select cron.schedule('escalar-alarmas', '* * * * *', $$
  select net.http_post(
    url := 'https://vzmnlkqdwuaiauznlijz.supabase.co/functions/v1/api/tick',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-clave-tick',
      (select decrypted_secret from vault.decrypted_secrets where name = 'clave_tick')),
    body := '{}'::jsonb)
$$);
```

**Sin este reloj no se envían los avisos de los dataloggers ni se escala.** Con él, el primer aviso sale en un minuto o menos.

### Opción B: servidor propio

```powershell
cd backend; npm install; npm start
```

Con `DATABASE_URL` en `backend/.env` apuntando a PostgreSQL. Sirve también la aplicación (`build/web`) y trae su propio reloj. Por defecto solo escucha en el mismo equipo: publícalo detrás de un proxy con HTTPS, que Microsoft exige para iniciar sesión.

## 4. Aplicación

Al subir los cambios a `main`, el flujo `deploy.yml` publica en GitHub Pages. Desde ahí usa la API de Supabase; en cualquier otro servidor usa `/api` del mismo sitio. Para otra dirección, compila con `--dart-define=API_URL=https://...`.

Si la aplicación se publica antes que la API, sigue mostrando las mediciones en modo de solo lectura.

## 5. Comprobación

1. Ingresa con un correo de `ADMIN_CORREOS`.
2. En **Parámetros**, no debe aparecer ningún aviso de configuración.
3. Envía una prueba a cada grupo y confirma que llega al canal.
4. Asigna los roles. Quien ingresa por primera vez queda como **Lector**.
5. Desactiva el flujo anterior de avisos para no recibirlos dos veces.

## Datos públicos que conviene cerrar

La base original permite leer `mediciones_dashboard` con la clave pública, sin iniciar sesión. Se dejó así porque es el respaldo de la aplicación. Cuando la API esté estable, retira ese acceso:

```sql
revoke select on public.mediciones_dashboard from anon;
```
