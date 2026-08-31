"use client";

import { FormEvent, useEffect, useMemo, useState } from "react";
import type { Shop } from "@pikup/shared";
import {
  createShop,
  deleteShop,
  updateShop,
} from "@/lib/adminData";
import { fetchAdminUsers, fetchShops, subscribeShops } from "@/lib/firestore";

type SellerOption = { id: number; name: string; email: string };

const emptyForm = {
  name: "",
  sellerId: "",
  description: "",
  phone: "",
  email: "",
  city: "",
  address: "",
  isActive: true,
};

export default function AdminShopsPage() {
  const [shops, setShops] = useState<Shop[] | null>(null);
  const [sellers, setSellers] = useState<SellerOption[]>([]);
  const [form, setForm] = useState(emptyForm);
  const [editingId, setEditingId] = useState<number | null>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const [showForm, setShowForm] = useState(false);

  useEffect(() => subscribeShops(setShops), []);
  useEffect(() => {
    fetchAdminUsers()
      .then((rows) =>
        setSellers(
          rows
            .filter((u) => u.role === "seller" || u.role === "admin")
            .map((u) => ({
              id: u.id || Number(u.uid) || 0,
              name: u.name,
              email: u.email,
            }))
            .filter((u) => u.id > 0),
        ),
      )
      .catch(() => setSellers([]));
  }, []);

  const sorted = useMemo(
    () => [...(shops ?? [])].sort((a, b) => a.name.localeCompare(b.name)),
    [shops],
  );

  function openCreate() {
    setEditingId(null);
    setForm(emptyForm);
    setShowForm(true);
    setMessage("");
    setError("");
  }

  function openEdit(shop: Shop) {
    setEditingId(shop.id);
    setForm({
      name: shop.name,
      sellerId: String(shop.sellerId || ""),
      description: shop.description ?? "",
      phone: shop.phone ?? "",
      email: shop.email ?? "",
      city: shop.city ?? "",
      address: shop.address ?? "",
      isActive: shop.isActive,
    });
    setShowForm(true);
    setMessage("");
    setError("");
  }

  async function refreshShops() {
    try {
      setShops(await fetchShops());
    } catch {
      /* subscribe will retry */
    }
  }

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const sellerId = Number(form.sellerId);
      if (!form.name.trim()) throw new Error("Shop name is required");
      if (!sellerId) throw new Error("Select a seller / owner id");

      if (editingId == null) {
        await createShop({
          name: form.name.trim(),
          sellerId,
          description: form.description.trim() || undefined,
          phone: form.phone.trim() || undefined,
          email: form.email.trim() || undefined,
          city: form.city.trim() || undefined,
          address: form.address.trim() || undefined,
          isActive: form.isActive,
        });
        setMessage("Shop created");
      } else {
        await updateShop(editingId, {
          name: form.name.trim(),
          sellerId,
          description: form.description.trim(),
          phone: form.phone.trim(),
          email: form.email.trim(),
          city: form.city.trim(),
          address: form.address.trim(),
          isActive: form.isActive,
        });
        setMessage("Shop updated");
      }
      setShowForm(false);
      setEditingId(null);
      setForm(emptyForm);
      await refreshShops();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Save failed");
    } finally {
      setBusy(false);
    }
  }

  async function toggleActive(shop: Shop) {
    setBusy(true);
    setError("");
    try {
      await updateShop(shop.id, { isActive: !shop.isActive });
      setMessage(`${shop.name} is now ${!shop.isActive ? "active" : "inactive"}`);
      await refreshShops();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Update failed");
    } finally {
      setBusy(false);
    }
  }

  async function onDelete(shop: Shop) {
    if (!window.confirm(`Delete shop “${shop.name}” and its products?`)) return;
    setBusy(true);
    setError("");
    try {
      await deleteShop(shop.id);
      setMessage(`Deleted ${shop.name}`);
      await refreshShops();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Delete failed");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h1 className="font-display text-lg font-bold">Shops</h1>
        <button type="button" className="btn-primary px-3 py-2 text-sm" onClick={openCreate}>
          Add shop
        </button>
      </div>

      {message && <p className="mt-3 text-sm text-green-700">{message}</p>}
      {error && <p className="mt-3 text-sm text-red-600">{error}</p>}

      {showForm && (
        <form onSubmit={onSubmit} className="card mt-4 space-y-3 p-4">
          <h2 className="font-semibold">
            {editingId == null ? "New shop" : `Edit shop #${editingId}`}
          </h2>
          <input
            className="input"
            placeholder="Shop name"
            value={form.name}
            onChange={(e) => setForm((f) => ({ ...f, name: e.target.value }))}
            required
          />
          <div className="grid gap-3 sm:grid-cols-2">
            <select
              className="input"
              value={form.sellerId}
              onChange={(e) => setForm((f) => ({ ...f, sellerId: e.target.value }))}
              required
            >
              <option value="">Seller / owner</option>
              {sellers.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.name} ({s.email})
                </option>
              ))}
            </select>
            <input
              className="input"
              placeholder="Or seller id"
              value={form.sellerId}
              onChange={(e) => setForm((f) => ({ ...f, sellerId: e.target.value }))}
            />
          </div>
          <textarea
            className="input min-h-[72px]"
            placeholder="Description"
            value={form.description}
            onChange={(e) => setForm((f) => ({ ...f, description: e.target.value }))}
          />
          <div className="grid gap-3 sm:grid-cols-2">
            <input
              className="input"
              placeholder="Phone"
              value={form.phone}
              onChange={(e) => setForm((f) => ({ ...f, phone: e.target.value }))}
            />
            <input
              className="input"
              type="email"
              placeholder="Email"
              value={form.email}
              onChange={(e) => setForm((f) => ({ ...f, email: e.target.value }))}
            />
            <input
              className="input"
              placeholder="City"
              value={form.city}
              onChange={(e) => setForm((f) => ({ ...f, city: e.target.value }))}
            />
            <input
              className="input"
              placeholder="Address"
              value={form.address}
              onChange={(e) => setForm((f) => ({ ...f, address: e.target.value }))}
            />
          </div>
          <label className="flex items-center gap-2 text-sm">
            <input
              type="checkbox"
              checked={form.isActive}
              onChange={(e) => setForm((f) => ({ ...f, isActive: e.target.checked }))}
            />
            Active (visible to buyers)
          </label>
          <div className="flex gap-2">
            <button type="submit" className="btn-primary px-3 py-2 text-sm" disabled={busy}>
              {busy ? "Saving…" : editingId == null ? "Create shop" : "Save changes"}
            </button>
            <button
              type="button"
              className="rounded-lg border px-3 py-2 text-sm"
              onClick={() => setShowForm(false)}
              disabled={busy}
            >
              Cancel
            </button>
          </div>
        </form>
      )}

      {shops === null && (
        <p className="mt-4 text-sm text-neutral-500">Loading shops…</p>
      )}
      {shops && !sorted.length && (
        <p className="mt-4 text-sm text-neutral-500">No shops yet. Add one above.</p>
      )}

      <ul className="mt-4 space-y-2">
        {sorted.map((s) => (
          <li key={s.id} className="card p-3 text-sm">
            <div className="flex flex-wrap items-start justify-between gap-3">
              <div>
                <p className="font-semibold">{s.name}</p>
                <p className="text-xs text-neutral-500">
                  #{s.id} · Seller {s.sellerId || "—"} · {s.city ?? "No city"} ·{" "}
                  {s.isActive ? "Active" : "Inactive"}
                </p>
                {s.phone && <p className="mt-1 text-xs text-neutral-600">{s.phone}</p>}
              </div>
              <div className="flex flex-wrap gap-2">
                <button
                  type="button"
                  className="rounded-lg border px-2 py-1 text-xs"
                  onClick={() => openEdit(s)}
                  disabled={busy}
                >
                  Edit
                </button>
                <button
                  type="button"
                  className="rounded-lg border px-2 py-1 text-xs"
                  onClick={() => toggleActive(s)}
                  disabled={busy}
                >
                  {s.isActive ? "Deactivate" : "Activate"}
                </button>
                <button
                  type="button"
                  className="rounded-lg border border-red-200 px-2 py-1 text-xs text-red-700"
                  onClick={() => onDelete(s)}
                  disabled={busy}
                >
                  Delete
                </button>
              </div>
            </div>
          </li>
        ))}
      </ul>
    </div>
  );
}
