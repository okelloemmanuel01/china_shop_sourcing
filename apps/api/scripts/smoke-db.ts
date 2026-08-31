import "dotenv/config";
import { query, isLocalSqlite } from "../src/db/pool.js";

async function main() {
  console.log("sqlite?", isLocalSqlite());
  const r = await query("SELECT 1 as ok");
  console.log(r.rows);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
