import { readFile } from 'node:fs/promises';
import { neon } from '@neondatabase/serverless';

if (!process.env.DATABASE_URL) throw new Error('Set DATABASE_URL before migrating.');
const sql = neon(process.env.DATABASE_URL);
const initial = await readFile(new URL('./001_ledger.sql', import.meta.url), 'utf8');
const owner = await readFile(new URL('./002_ledger_owner.sql', import.meta.url), 'utf8');
const statements = initial.split(';').filter((statement) => statement.trim());
await sql.transaction([...statements, owner].map((statement) => sql.query(statement)));
console.log('Neon ledger schema is ready.');
