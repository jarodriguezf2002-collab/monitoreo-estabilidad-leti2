// Entrada para Supabase Edge Functions. Publicar con: supabase functions deploy api --no-verify-jwt
// (la verificación de identidad la hace el núcleo contra Microsoft Entra).
import * as jose from 'jose';
import postgres from 'postgres';
import { crearApi } from './nucleo.js';

const sql = postgres(Deno.env.get('SUPABASE_DB_URL')!, { prepare: false, max: 3 });
const api = crearApi({
  jose,
  q: async (texto: string, params: unknown[] = []) => [...(await sql.unsafe(texto, params as never[]))],
  env: Deno.env.toObject(),
});

Deno.serve((req: Request) => api.manejar(req));
