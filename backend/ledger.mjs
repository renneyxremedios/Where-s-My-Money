import { neon } from '@neondatabase/serverless';

export function neonLedger(databaseUrl) {
  const sql = neon(databaseUrl);
  return {
    async deletionReady() {
      const [row] = await sql`
        SELECT EXISTS (
          SELECT 1 FROM pg_constraint AS constraint_info
          JOIN pg_class AS target ON target.oid = constraint_info.confrelid
          JOIN pg_namespace AS target_schema ON target_schema.oid = target.relnamespace
          WHERE constraint_info.conrelid = 'money.ledgers'::regclass
            AND constraint_info.conname = 'ledgers_auth_user_fkey'
            AND constraint_info.contype = 'f' AND constraint_info.confdeltype = 'c'
            AND constraint_info.convalidated
            AND target_schema.nspname = 'neon_auth' AND target.relname = 'user'
        ) AS ready
      `;
      return row.ready === true;
    },
    async read(userId) {
      const [row] = await sql`
        SELECT revision, snapshot FROM money.ledgers WHERE user_id = ${userId}
      `;
      return row ?? { revision: 0, snapshot: null };
    },
    async write(userId, revision, snapshot) {
      if (revision === 0) {
        const [row] = await sql`
          INSERT INTO money.ledgers (user_id, revision, snapshot)
          VALUES (${userId}, 1, ${snapshot}) ON CONFLICT DO NOTHING
          RETURNING revision
        `;
        return row;
      }
      const [row] = await sql`
        UPDATE money.ledgers SET revision = revision + 1, snapshot = ${snapshot}
        WHERE user_id = ${userId} AND revision = ${revision} RETURNING revision
      `;
      return row;
    },
    async import(userId, snapshot) {
      const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(snapshot));
      const key = Array.from(new Uint8Array(hash), (byte) => byte.toString(16).padStart(2, '0')).join('');
      const [row] = await sql`
        INSERT INTO money.ledgers (user_id, revision, snapshot, import_key)
        VALUES (${userId}, 1, ${snapshot}, ${key})
        ON CONFLICT (user_id) DO UPDATE SET import_key = EXCLUDED.import_key
        WHERE ledgers.import_key = EXCLUDED.import_key
        RETURNING revision
      `;
      return row;
    },
  };
}
