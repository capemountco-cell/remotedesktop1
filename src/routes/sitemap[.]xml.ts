import { createFileRoute } from "@tanstack/react-router";

import { allPublicPages } from "@/content/site";
import { SITE_URL } from "@/lib/seo";

const esc = (s: string) =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

/**
 * Built per request from the content files, so a scheduled guide appears on its publish day.
 * Desk has no public user-generated pages: Macs, accounts and usage in the database are private
 * and never listed here. Private routes (/aaravos, /download/*) are noindex and disallowed.
 */
function sitemap() {
  const urls = allPublicPages()
    .map(
      (p) =>
        `  <url>\n    <loc>${esc(SITE_URL + p.path)}</loc>\n    <lastmod>${p.lastmod}</lastmod>\n    <priority>${p.priority.toFixed(1)}</priority>\n  </url>`,
    )
    .join("\n");
  return `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls}\n</urlset>\n`;
}

export const Route = createFileRoute("/sitemap.xml")({
  server: {
    handlers: {
      GET: () =>
        new Response(sitemap(), {
          headers: {
            "content-type": "application/xml; charset=utf-8",
            "cache-control": "public, max-age=3600",
          },
        }),
    },
  },
});
