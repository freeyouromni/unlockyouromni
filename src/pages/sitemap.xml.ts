const today = new Date().toISOString().slice(0, 10);

export const GET = () =>
  new Response(`<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
  <url>
    <loc>https://freeyouromni.com/</loc>
    <lastmod>${today}</lastmod>
  </url>
</urlset>
`);
