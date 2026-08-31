import "dotenv/config";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { getPool } from "./pool.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const schemaPath = path.join(__dirname, "schema.sql");

async function main() {
  const pool = getPool();
  const schema = fs.readFileSync(schemaPath, "utf8");
  await pool.query(schema);

  const statusMigrationPath = path.join(__dirname, "migrate-order-statuses.sql");
  if (fs.existsSync(statusMigrationPath)) {
    const statusMigration = fs.readFileSync(statusMigrationPath, "utf8");
    await pool.query(statusMigration);
    console.log("Order status migration applied");
  }

  console.log("Schema applied successfully");
  await pool.end();
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
