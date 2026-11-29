import type { MetadataRoute } from "next";

const SITE_ORIGIN = "https://srikandibuana.vercel.app";

/**
 * Only intentionally public, stable routes are listed.
 * Authenticated workspaces, APIs, private documents and member records are
 * deliberately excluded. Dynamic content must be added only after its
 * publication status and public visibility are verified server-side.
 */
const PUBLIC_ROUTES = [
  "/",
  "/profil",
  "/program",
  "/pelatihan",
  "/kegiatan",
  "/kabar",
  "/galeri",
  "/kemitraan",
  "/dokumen",
  "/faq",
  "/kontak",
  "/gabung",
  "/kebijakan",
  "/privasi",
  "/kebijakan/syarat-ketentuan",
  "/kebijakan/penyangkalan",
  "/kebijakan/privasi",
  "/kebijakan/cookie",
  "/kebijakan/hak-data-pribadi",
  "/kebijakan/keamanan-informasi",
  "/kebijakan/publikasi",
  "/kebijakan/pengaduan",
  "/kebijakan/aksesibilitas",
  "/kebijakan/bantuan",
] as const;

export default function sitemap(): MetadataRoute.Sitemap {
  return PUBLIC_ROUTES.map((route) => ({
    url: new URL(route, SITE_ORIGIN).toString(),
    changeFrequency: route === "/" ? "weekly" : "monthly",
    priority: route === "/" ? 1 : route.startsWith("/kebijakan") ? 0.4 : 0.7,
  }));
}
