"use client";

import { useEffect, useState } from "react";
import { subscribeAdminUsers } from "@/lib/firestore";

type UserRow = {
  id: string;
  name: string;
  email: string;
  role: string;
};

export default function AdminUsersPage() {
  const [users, setUsers] = useState<UserRow[] | null>(null);
  const [error, setError] = useState("");

  useEffect(() => {
    try {
      return subscribeAdminUsers((rows) => {
        setUsers(rows);
        setError("");
      });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to load users");
      setUsers([]);
      return () => {};
    }
  }, []);

  const list = (users ?? []).filter((u) => u.role !== "delivery");

  return (
    <div>
      <h1 className="font-display text-lg font-bold">Users</h1>
      {users === null && (
        <p className="mt-4 text-sm text-neutral-500">Loading users…</p>
      )}
      {error && <p className="mt-4 text-sm text-red-600">{error}</p>}
      {users && !list.length && !error && (
        <p className="mt-4 text-sm text-neutral-500">
          No users found. If this stays empty, check Firestore data or start the API.
        </p>
      )}
      <ul className="mt-4 space-y-2">
        {list.map((u) => (
          <li key={u.id} className="card flex justify-between p-3 text-sm">
            <div>
              <p className="font-semibold">{u.name || "Unnamed"}</p>
              <p className="text-xs text-neutral-500">{u.email || "—"}</p>
            </div>
            <span className="rounded bg-neutral-100 px-2 py-1 text-xs capitalize">
              {u.role || "user"}
            </span>
          </li>
        ))}
      </ul>
    </div>
  );
}
