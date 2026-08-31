import pg from "pg";
import { isSqliteUrl, sqliteQuery } from "./sqlite.js";

const { Pool } = pg;

let pool: pg.Pool | null = null;

function useSqlite(): boolean {
  const url = process.env.DATABASE_URL;
  // Default to local SQLite for payments when no Postgres URL is configured.
  return !url || isSqliteUrl(url);
}

export function getPool(): pg.Pool {
  if (useSqlite()) {
    throw new Error("getPool() is not used in SQLite mode");
  }
  const url = process.env.DATABASE_URL!;
  if (!pool) {
    pool = new Pool({
      connectionString: url,
      ssl: url.includes("localhost") ? undefined : { rejectUnauthorized: false },
    });
  }
  return pool;
}

export async function query<T extends pg.QueryResultRow = pg.QueryResultRow>(
  text: string,
  params?: unknown[],
): Promise<pg.QueryResult<T>> {
  if (useSqlite()) {
    return sqliteQuery<T>(text, params ?? []);
  }
  return getPool().query<T>(text, params);
}

export function isLocalSqlite(): boolean {
  return useSqlite();
}
