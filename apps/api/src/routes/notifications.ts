import { Router } from "express";
import { requireAuth } from "../middleware/auth.js";
import {
  listNotifications,
  markNotificationsRead,
} from "../services/notifications.js";

export const notificationsRouter = Router();

notificationsRouter.get("/", requireAuth, async (req, res) => {
  const unreadOnly = String(req.query.unread ?? "") === "1";
  const items = await listNotifications(req.user!.id, unreadOnly);
  res.json({
    items,
    unreadCount: items.filter((item) => !item.read).length,
  });
});

notificationsRouter.post("/read-all", requireAuth, async (req, res) => {
  await markNotificationsRead(req.user!.id);
  res.json({ ok: true });
});

notificationsRouter.post("/:id/read", requireAuth, async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isFinite(id)) {
    res.status(400).json({ error: "Invalid notification id" });
    return;
  }
  await markNotificationsRead(req.user!.id, id);
  res.json({ ok: true });
});
