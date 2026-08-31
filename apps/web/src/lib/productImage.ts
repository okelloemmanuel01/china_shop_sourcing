/** Resize Cloudinary originals so product cards don't download full photos. */
export function catalogImageUrl(
  url: string | undefined | null,
  width: number,
): string | undefined {
  if (!url) return undefined;
  const marker = "/image/upload/";
  const idx = url.indexOf(marker);
  if (idx === -1) return url;
  const rest = url.slice(idx + marker.length);
  if (rest.startsWith("w_") || rest.startsWith("f_auto") || rest.startsWith("q_auto")) {
    return url;
  }
  return `${url.slice(0, idx + marker.length)}w_${Math.max(80, Math.round(width))},c_fill,q_auto,f_auto/${rest}`;
}
