import { readFile } from 'node:fs/promises';
import { neon } from '@neondatabase/serverless';

if (!process.env.DATABASE_URL) throw new Error('Set DATABASE_URL before migrating.');
const sql = neon(process.env.DATABASE_URL);
const migration = await readFile(new URL('./001_ledger.sql', import.meta.url), 'utf8');
await sql.transaction(migration.split(';').filter((statement) => statement.trim()).map((statement) => sql.query(statement)));
console.log('Neon ledger schema is ready.');
