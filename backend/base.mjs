// Conexión a la base: PostgreSQL real si hay DATABASE_URL; si no, PostgreSQL embebido (PGlite).
import { mkdir, readFile, readdir } from 'node:fs/promises';

const MIGRACIONES = new URL('../supabase/migrations/', import.meta.url);

async function migrar(ejecutar) {
  for (const f of (await readdir(MIGRACIONES)).sort()) {
    await ejecutar(await readFile(new URL(f, MIGRACIONES), 'utf8'));
  }
}

export async function abrirBase({ url, carpeta } = {}) {
  if (url) {
    const { default: pg } = await import('pg');
    const grupo = new pg.Pool({ connectionString: url, max: 5 });
    await migrar((s) => grupo.query(s));
    return { q: async (s, p) => (await grupo.query(s, p)).rows, cerrar: () => grupo.end(), tipo: 'PostgreSQL' };
  }
  const { PGlite } = await import('@electric-sql/pglite');
  if (carpeta) await mkdir(carpeta, { recursive: true });
  const db = await PGlite.create(carpeta);
  await migrar((s) => db.exec(s));
  return { q: async (s, p) => (await db.query(s, p)).rows, cerrar: () => db.close(), tipo: 'PostgreSQL embebido' };
}
