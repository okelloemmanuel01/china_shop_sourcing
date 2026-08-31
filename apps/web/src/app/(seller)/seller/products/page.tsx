"use client";

import { useEffect, useMemo, useState } from "react";
import type { Product, ProductOrderUnit, Shop } from "@pikup/shared";
import { finalPrice, hasDiscount, orderUnitLabel } from "@pikup/shared";
import { useAuth } from "@/lib/auth";
import { uploadProductImage } from "@/lib/cloudinary";
import {
  PRODUCT_CATEGORIES,
  createProduct,
  deleteProduct,
  fetchProducts,
  subscribeProducts,
  subscribeShops,
  updateProductFields,
} from "@/lib/firestore";
import { findShopForSeller } from "@/lib/sellerShop";
import { catalogImageUrl } from "@/lib/productImage";
import { useNotifications } from "@/lib/notifications";

export default function SellerProductsPage() {
  const { profile } = useAuth();
  const { notifyLocal } = useNotifications();
  const [products, setProducts] = useState<Product[]>([]);
  const [shops, setShops] = useState<Shop[]>([]);
  const [editing, setEditing] = useState<string | null>(null);
  const [salePrice, setSalePrice] = useState("");
  const [flash, setFlash] = useState(true);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const [showForm, setShowForm] = useState(false);
  const [formProductId, setFormProductId] = useState<string | null>(null);

  const [name, setName] = useState("");
  const [description, setDescription] = useState("");
  const [price, setPrice] = useState("");
  const [discount, setDiscount] = useState("");
  const [category, setCategory] = useState<string>(PRODUCT_CATEGORIES[0]);
  const [stock, setStock] = useState("0");
  const [orderUnit, setOrderUnit] = useState<ProductOrderUnit>("moq");
  const [orderQty, setOrderQty] = useState("");
  const [markFlash, setMarkFlash] = useState(false);
  const [imageFile, setImageFile] = useState<File | null>(null);
  const [imagePreview, setImagePreview] = useState("");
  const [imageUrl, setImageUrl] = useState("");

  useEffect(() => subscribeProducts(setProducts, { preferFirestore: true }), []);
  useEffect(() => subscribeShops(setShops), []);

  const myShop = useMemo(
    () => findShopForSeller(shops, profile),
    [shops, profile],
  );

  const myProducts = useMemo(
    () => (myShop ? products.filter((p) => p.shopId === myShop.id) : []),
    [products, myShop],
  );

  function resetAddForm() {
    setName("");
    setDescription("");
    setPrice("");
    setDiscount("");
    setCategory(PRODUCT_CATEGORIES[0]);
    setStock("0");
    setOrderUnit("moq");
    setOrderQty("");
    setMarkFlash(false);
    setImageFile(null);
    setImagePreview("");
    setImageUrl("");
    setFormProductId(null);
  }

  function fillForm(product: Product) {
    setName(product.name);
    setDescription(product.description ?? "");
    setPrice(String(product.price));
    setDiscount(
      product.discountPrice != null && product.discountPrice > 0
        ? String(product.discountPrice)
        : "",
    );
    setCategory(
      product.categoryName &&
        PRODUCT_CATEGORIES.includes(
          product.categoryName as (typeof PRODUCT_CATEGORIES)[number],
        )
        ? product.categoryName
        : PRODUCT_CATEGORIES[0],
    );
    setStock(String(product.stockQuantity ?? 0));
    setOrderUnit(product.orderUnit ?? "moq");
    setOrderQty(
      product.orderQuantity != null ? String(product.orderQuantity) : "",
    );
    setMarkFlash(Boolean(product.isFlashSale && product.discountPrice));
    setImageFile(null);
    setImagePreview("");
    setImageUrl(product.image ?? "");
    setFormProductId(product.id);
  }

  function closeForm() {
    setShowForm(false);
    resetAddForm();
  }

  function onPickImage(file: File | null) {
    setImageFile(file);
    if (imagePreview.startsWith("blob:")) URL.revokeObjectURL(imagePreview);
    setImagePreview(file ? URL.createObjectURL(file) : "");
  }

  async function saveFlashSale(product: Product) {
    const nextPrice = Number(salePrice);
    setError("");
    setMessage("");
    if (!Number.isFinite(nextPrice) || nextPrice <= 0) {
      setError("Enter a valid flash sale price.");
      return;
    }
    if (nextPrice >= product.price) {
      setError(
        `Flash price must be lower than UGX ${product.price.toLocaleString()}.`,
      );
      return;
    }

    setBusy(true);
    try {
      await updateProductFields(product.id, {
        discount_price: nextPrice,
        is_flash_sale: flash,
      });
      const refreshed = await fetchProducts({ preferFirestore: true });
      setProducts(refreshed);
      setEditing(null);
      setSalePrice("");
      const body = flash
        ? `“${product.name}” is on flash sale and will show on the customer home.`
        : `Discount saved on “${product.name}”.`;
      setMessage(body);
      notifyLocal({ title: "Product updated", body, href: "/seller/products/" });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not save flash sale");
    } finally {
      setBusy(false);
    }
  }

  async function onDeleteProduct(product: Product) {
    if (!window.confirm(`Delete “${product.name}”? This cannot be undone.`)) {
      return;
    }
    setError("");
    setMessage("");
    setBusy(true);
    try {
      await deleteProduct(product.id, product.syncId);
      setProducts((prev) => prev.filter((p) => p.id !== product.id));
      setEditing((current) => (current === product.id ? null : current));
      if (formProductId === product.id) closeForm();
      setMessage(`“${product.name}” was deleted.`);
      notifyLocal({
        title: "Product deleted",
        body: `“${product.name}” was removed from your shop.`,
        href: "/seller/products/",
      });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not delete product");
    } finally {
      setBusy(false);
    }
  }

  async function onSaveProduct(e: React.FormEvent) {
    e.preventDefault();
    if (!myShop) return;
    setError("");
    setMessage("");

    const parsedPrice = Number(price);
    if (!name.trim()) {
      setError("Product name is required.");
      return;
    }
    if (!Number.isFinite(parsedPrice) || parsedPrice <= 0) {
      setError("Enter a valid price.");
      return;
    }

    const discountText = discount.trim();
    const parsedDiscount = discountText ? Number(discountText) : undefined;
    if (
      parsedDiscount != null &&
      (!Number.isFinite(parsedDiscount) || parsedDiscount <= 0)
    ) {
      setError("Enter a valid discount price, or leave it blank.");
      return;
    }
    if (parsedDiscount != null && parsedDiscount >= parsedPrice) {
      setError("Discount price must be lower than the regular price.");
      return;
    }

    const parsedOrderQty = Math.floor(Number(orderQty));
    if (!Number.isFinite(parsedOrderQty) || parsedOrderQty < 1) {
      setError(
        orderUnit === "moq"
          ? "Enter the minimum order quantity."
          : "Enter how many pieces are in one carton or dozen.",
      );
      return;
    }

    const editingProduct = formProductId
      ? myProducts.find((p) => p.id === formProductId)
      : undefined;

    setBusy(true);
    try {
      let image = imageUrl.trim() || editingProduct?.image || undefined;
      if (imageFile) {
        image = await uploadProductImage(imageFile, myShop.id);
      }
      if (!image) {
        setError("Add a product image (upload or paste an image URL).");
        setBusy(false);
        return;
      }

      const categoryIndex = PRODUCT_CATEGORIES.indexOf(
        category as (typeof PRODUCT_CATEGORIES)[number],
      );
      const categoryId = categoryIndex >= 0 ? categoryIndex + 1 : 1;
      const stockQuantity = Math.max(0, Math.floor(Number(stock) || 0));
      const isFlashSale = Boolean(markFlash && parsedDiscount != null);

      if (editingProduct) {
        await updateProductFields(editingProduct.id, {
          name: name.trim(),
          description: description.trim() || "",
          price: parsedPrice,
          discount_price: parsedDiscount ?? null,
          is_flash_sale: isFlashSale,
          category_name: category,
          category_id: categoryId,
          stock_quantity: stockQuantity,
          order_unit: orderUnit,
          order_quantity: parsedOrderQty,
          image,
        });
        const refreshed = await fetchProducts({ preferFirestore: true });
        setProducts(refreshed);
        closeForm();
        setMessage(`“${name.trim()}” was updated.`);
        notifyLocal({
          title: "Product updated",
          body: `“${name.trim()}” was saved.`,
          href: "/seller/products/",
        });
        return;
      }

      const created = await createProduct({
        shopId: myShop.id,
        shopName: myShop.name,
        name: name.trim(),
        description: description.trim() || undefined,
        price: parsedPrice,
        discountPrice: parsedDiscount,
        isFlashSale,
        categoryName: category,
        stockQuantity,
        orderUnit,
        orderQuantity: parsedOrderQty,
        image,
      });

      setProducts((prev) => [created, ...prev.filter((p) => p.id !== created.id)]);
      const refreshed = await fetchProducts({ preferFirestore: true });
      setProducts(refreshed);
      closeForm();
      setMessage(`“${created.name}” was added to ${myShop.name}.`);
      notifyLocal({
        title: "Product added",
        body: `“${created.name}” is now listed in ${myShop.name}.`,
        href: "/seller/products/",
      });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not save product");
    } finally {
      setBusy(false);
    }
  }

  if (!myShop) {
    return (
      <p className="text-sm text-neutral-600">
        No shop linked to your account. Set up your shop in{" "}
        <a href="/seller/settings/" className="underline">
          Shop settings
        </a>
        .
      </p>
    );
  }

  return (
    <div>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h1 className="font-display text-lg font-bold">
          My Products ({myProducts.length})
        </h1>
        <button
          type="button"
          className="btn-primary text-xs"
          onClick={() => {
            if (showForm) {
              closeForm();
            } else {
              resetAddForm();
              setShowForm(true);
            }
            setError("");
            setMessage("");
          }}
        >
          {showForm ? "Close" : "Add product"}
        </button>
      </div>

      {message && <p className="mt-2 text-sm text-green-700">{message}</p>}
      {error && <p className="mt-2 text-sm text-red-600">{error}</p>}

      {showForm && (
        <form
          onSubmit={(e) => void onSaveProduct(e)}
          className="card mt-4 space-y-3 p-4"
        >
          <h2 className="font-display text-sm font-bold">
            {formProductId ? "Edit product" : "New product"}
          </h2>
          <input
            className="input"
            placeholder="Product name"
            value={name}
            onChange={(e) => setName(e.target.value)}
            required
            disabled={busy}
          />
          <textarea
            className="input min-h-[80px]"
            placeholder="Description (optional)"
            value={description}
            onChange={(e) => setDescription(e.target.value)}
            disabled={busy}
          />
          <div className="space-y-2 rounded-xl border border-neutral-200 p-3">
            <p className="text-xs font-medium text-neutral-700">
              Order quantity
            </p>
            <div className="flex flex-wrap gap-3">
              <label className="flex items-center gap-2 text-xs">
                <input
                  type="radio"
                  name="orderUnit"
                  checked={orderUnit === "moq"}
                  onChange={() => setOrderUnit("moq")}
                  disabled={busy}
                />
                MOQ (minimum order quantity)
              </label>
              <label className="flex items-center gap-2 text-xs">
                <input
                  type="radio"
                  name="orderUnit"
                  checked={orderUnit === "carton"}
                  onChange={() => setOrderUnit("carton")}
                  disabled={busy}
                />
                Carton
              </label>
              <label className="flex items-center gap-2 text-xs">
                <input
                  type="radio"
                  name="orderUnit"
                  checked={orderUnit === "dozen"}
                  onChange={() => {
                    setOrderUnit("dozen");
                    if (!orderQty.trim()) setOrderQty("12");
                  }}
                  disabled={busy}
                />
                Dozen
              </label>
            </div>
            <input
              className="input"
              type="number"
              min="1"
              step="1"
              placeholder={
                orderUnit === "carton"
                  ? "Pieces per carton"
                  : orderUnit === "dozen"
                    ? "Pieces per dozen"
                    : "Minimum order quantity"
              }
              value={orderQty}
              onChange={(e) => setOrderQty(e.target.value)}
              required
              disabled={busy}
            />
            <p className="text-[11px] text-neutral-500">
              {orderUnit === "carton" || orderUnit === "dozen"
                ? "Customers buy whole packs. Plus adds another pack (e.g. 30 → 60) and the pack price is added again."
                : "Customers can add one unit at a time and cannot go below this minimum."}
            </p>
          </div>
          <p className="text-xs font-medium text-neutral-700">
            Amount for one unit, carton or dozen
          </p>
          <div className="grid gap-3 sm:grid-cols-2">
            <input
              className="input"
              type="number"
              min="1"
              step="1"
              placeholder={
                orderUnit === "carton"
                  ? "Price for one carton (UGX)"
                  : orderUnit === "dozen"
                    ? "Price for one dozen (UGX)"
                    : "Price for one unit (UGX)"
              }
              value={price}
              onChange={(e) => setPrice(e.target.value)}
              required
              disabled={busy}
            />
            <input
              className="input"
              type="number"
              min="1"
              step="1"
              placeholder="Discount price (optional)"
              value={discount}
              onChange={(e) => setDiscount(e.target.value)}
              disabled={busy}
            />
          </div>
          <div className="grid gap-3 sm:grid-cols-2">
            <select
              className="input"
              value={category}
              onChange={(e) => setCategory(e.target.value)}
              disabled={busy}
            >
              {PRODUCT_CATEGORIES.map((c) => (
                <option key={c} value={c}>
                  {c}
                </option>
              ))}
            </select>
            <input
              className="input"
              type="number"
              min="0"
              step="1"
              placeholder="Stock"
              value={stock}
              onChange={(e) => setStock(e.target.value)}
              disabled={busy}
            />
          </div>
          <label className="flex items-center gap-2 text-xs">
            <input
              type="checkbox"
              checked={markFlash}
              onChange={(e) => setMarkFlash(e.target.checked)}
              disabled={busy || !discount.trim()}
            />
            Mark as flash sale (needs a discount price)
          </label>

          <div className="space-y-2">
            <p className="text-xs font-medium text-neutral-700">Product image</p>
            <input
              type="file"
              accept="image/*"
              disabled={busy}
              onChange={(e) => onPickImage(e.target.files?.[0] ?? null)}
              className="block w-full text-xs"
            />
            <input
              className="input"
              placeholder="Or paste image URL"
              value={imageUrl}
              onChange={(e) => setImageUrl(e.target.value)}
              disabled={busy}
            />
            {(imagePreview || imageUrl) && (
              // eslint-disable-next-line @next/next/no-img-element
              <img
                src={imagePreview || imageUrl}
                alt="Preview"
                className="h-24 w-24 rounded-lg object-cover"
              />
            )}
          </div>

          <button type="submit" className="btn-primary w-full py-2.5" disabled={busy}>
            {busy ? "Saving…" : formProductId ? "Save changes" : "Save product"}
          </button>
        </form>
      )}

      <ul className="mt-4 space-y-3">
        {myProducts.map((p) => (
          <li key={p.id} className="card p-3">
            <div className="flex gap-3">
              {p.image && (
                // eslint-disable-next-line @next/next/no-img-element
                <img
                  src={catalogImageUrl(p.image, 120)}
                  alt={p.name}
                  loading="lazy"
                  decoding="async"
                  className="h-14 w-14 rounded object-cover"
                />
              )}
              <div className="min-w-0 flex-1">
                <p className="font-semibold text-sm">{p.name}</p>
                <p className="text-xs text-neutral-500">
                  UGX {p.price.toLocaleString()}
                  {hasDiscount(p) && (
                    <span className="ml-2 font-bold text-sale">
                      → {finalPrice(p).toLocaleString()}
                    </span>
                  )}
                </p>
                {p.categoryName && (
                  <p className="text-[10px] text-neutral-400">{p.categoryName}</p>
                )}
                {orderUnitLabel(p) && (
                  <p className="text-[10px] font-semibold text-neutral-600">
                    {orderUnitLabel(p)}
                  </p>
                )}
                {p.isFlashSale && hasDiscount(p) && (
                  <span className="mt-1 inline-block rounded bg-red-50 px-2 py-0.5 text-[10px] font-bold text-red-700">
                    Flash Sale
                  </span>
                )}
              </div>
            </div>
            {editing === p.id ? (
              <div className="mt-3 space-y-2 border-t pt-3">
                <input
                  className="input"
                  type="number"
                  placeholder="Flash sale price"
                  value={salePrice}
                  onChange={(e) => setSalePrice(e.target.value)}
                  disabled={busy}
                />
                <label className="flex items-center gap-2 text-xs">
                  <input
                    type="checkbox"
                    checked={flash}
                    onChange={(e) => setFlash(e.target.checked)}
                    disabled={busy}
                  />
                  Show in Flash Sales on home
                </label>
                <div className="flex flex-wrap gap-2">
                  <button
                    type="button"
                    className="btn-primary text-xs"
                    onClick={() => void saveFlashSale(p)}
                    disabled={busy}
                  >
                    {busy ? "Saving…" : "Save"}
                  </button>
                  <button
                    type="button"
                    className="text-xs text-neutral-500"
                    onClick={() => setEditing(null)}
                    disabled={busy}
                  >
                    Cancel
                  </button>
                  <button
                    type="button"
                    className="rounded-lg border border-red-200 px-2 py-1 text-xs text-red-700"
                    onClick={() => void onDeleteProduct(p)}
                    disabled={busy}
                  >
                    Delete
                  </button>
                </div>
              </div>
            ) : (
              <div className="mt-2 flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  className="rounded-lg bg-accent px-2 py-1 text-xs font-semibold text-white"
                  onClick={() => {
                    fillForm(p);
                    setShowForm(true);
                    setEditing(null);
                    setError("");
                    setMessage("");
                    window.scrollTo({ top: 0, behavior: "smooth" });
                  }}
                >
                  Edit
                </button>
                <button
                  type="button"
                  className="text-xs font-semibold text-accent underline"
                  onClick={() => {
                    setEditing(p.id);
                    setSalePrice(String(p.discountPrice ?? ""));
                    setFlash(p.isFlashSale || !hasDiscount(p));
                    setError("");
                    setMessage("");
                  }}
                >
                  Flash Sale / Discount
                </button>
                <button
                  type="button"
                  className="rounded-lg border border-red-200 px-2 py-1 text-xs text-red-700"
                  onClick={() => void onDeleteProduct(p)}
                  disabled={busy}
                >
                  Delete
                </button>
              </div>
            )}
          </li>
        ))}
      </ul>

      {!myProducts.length && !showForm && (
        <p className="mt-6 text-sm text-neutral-500">
          No products yet. Tap <span className="font-semibold">Add product</span>{" "}
          to list your first item.
        </p>
      )}
    </div>
  );
}
