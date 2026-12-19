import { createFileRoute } from "@tanstack/react-router";

import { deskCount } from "@/lib/desk-db.server";

const DOWNLOADS =
  "https://qxicmbqqyedtggaowvrr.supabase.co/storage/v1/object/public/desk-downloads";
const FILES: Record<string, string> = {
  mac: `${DOWNLOADS}/Desk.dmg`,
  iphone: `${DOWNLOADS}/Desk.ipa`,
};

/**
 * /download/mac and /download/iphone: count the download for /aaravos, then send the browser to
 * the file. Counting never blocks or breaks the download.
 */
export const Route = createFileRoute("/download/$platform")({
  server: {
    handlers: {
      GET: async ({ params }) => {
        const file = FILES[params.platform];
        if (!file) return new Response("Not found", { status: 404 });
        await Promise.race([
          deskCount(`site_dl:${params.platform}`).catch(() => null),
          new Promise((r) => setTimeout(r, 1500)),
        ]);
        return new Response(null, {
          status: 302,
          headers: {
            Location: file,
            "cache-control": "no-store",
            "x-robots-tag": "noindex, nofollow",
          },
        });
      },
    },
  },
});
