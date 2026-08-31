"use client";

import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  getFirestore,
  setDoc,
  type Firestore,
} from "firebase/firestore";
import { getFirebaseApp } from "./firebase";

let db: Firestore | null = null;

export function getClientFirestore(): Firestore {
  if (!db) {
    db = getFirestore(getFirebaseApp());
  }
  return db;
}

export async function listCollectionDocs(
  name: string,
): Promise<Array<{ id: string; data: Record<string, unknown> }>> {
  const snap = await getDocs(collection(getClientFirestore(), name));
  return snap.docs.map((d) => ({
    id: d.id,
    data: d.data() as Record<string, unknown>,
  }));
}

export async function setFirestoreDoc(
  collectionName: string,
  id: string,
  data: Record<string, unknown>,
  merge = true,
) {
  await setDoc(doc(getClientFirestore(), collectionName, id), data, { merge });
}

export async function deleteFirestoreDoc(collectionName: string, id: string) {
  await deleteDoc(doc(getClientFirestore(), collectionName, id));
}

export async function getFirestoreDoc(
  collectionName: string,
  id: string,
): Promise<Record<string, unknown> | null> {
  const snap = await getDoc(doc(getClientFirestore(), collectionName, id));
  if (!snap.exists()) return null;
  return snap.data() as Record<string, unknown>;
}
