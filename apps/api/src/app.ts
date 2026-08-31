import cors from "cors";
import express from "express";
import { usersRouter } from "./routes/users.js";
import { productsRouter } from "./routes/products.js";
import { catalogRouter } from "./routes/catalog.js";
import { shopsRouter } from "./routes/shops.js";
import { ordersRouter } from "./routes/orders.js";
import { paymentsRouter } from "./routes/payments.js";
import { walletsRouter } from "./routes/wallets.js";
import { settingsRouter } from "./routes/settings.js";
import { withdrawalsRouter } from "./routes/withdrawals.js";
import { notificationsRouter } from "./routes/notifications.js";
import { query } from "./db/pool.js";

export function createApp() {
  const app = express();
  app.use(cors());
  app.use(express.json());

  app.get("/ping", (_req, res) => {
    res.json({ ok: true, ping: true });
  });

  app.get("/health", async (_req, res) => {
    try {
      await query("SELECT 1 as ok");
      res.json({ ok: true, service: "pikup-api", sqlite: process.env.DATABASE_URL?.startsWith("sqlite:") !== false });
    } catch (err) {
      res.status(503).json({
        ok: false,
        error: err instanceof Error ? err.message : "Database unavailable",
      });
    }
  });

  app.use("/users", usersRouter);
  app.use("/catalog", catalogRouter);
  app.use("/products", productsRouter);
  app.use("/shops", shopsRouter);
  app.use("/orders", ordersRouter);
  app.use("/payments", paymentsRouter);
  app.use("/wallets", walletsRouter);
  app.use("/settings", settingsRouter);
  app.use("/withdrawals", withdrawalsRouter);
  app.use("/notifications", notificationsRouter);

  app.use((_req, res) => {
    res.status(404).json({ error: "Not found" });
  });

  return app;
}
