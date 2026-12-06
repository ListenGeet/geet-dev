# SEO implementation report

Last verified: 2026-12-06. The same code changes were pushed to `listengeet/geet-dev` and `listengeet/geet`.

## Implemented and verified

- Preview deployments and `dev.listengeet.com` receive `X-Robots-Tag: noindex, nofollow`; non-production robots rules disallow all. The API sends `X-Robots-Tag: noindex` and disallows all in its robots file.
- Production robots rules allow public pages, exclude API/private routes and query URLs, and point to `/sitemap.xml`. The root sitemap index and `/sitemap/{id}.xml` shard both return valid XML. The current catalogue contains 137 ready songs and 81 artist keys; private playlists are omitted.
- Existing public routes (`/`, `/t/{id}`, `/artist/{key}`, terms, privacy and copyright) render server content. Song and artist pages have canonical metadata, bounded titles/descriptions, Open Graph/Twitter metadata, escaped JSON-LD, and visible plus structured breadcrumbs. Home has WebSite/SearchAction and Organization JSON-LD.
- Search pages are `noindex, follow`. Account, chat, friends, jam, assistant, admin, upload, library, playlist and offline routes are excluded from indexing.
- Existing custom 404 returns 404. Empty artist pages return 404/noindex. Removed/hidden songs return 410 from the API and the web proxy, with no public cache; ready songs alone enter the sitemap.
- Audio starts with `preload="none"`; public page responses have a 60-second shared cache with stale revalidation. Fonts already use `next/font` with `display: swap`; cover images have dimensions, sizes and descriptive alt text.

## Validation results

- Development web and API TypeScript checks passed. A Development web production build passed and included the sitemap index and shard routes. `git diff --check` passed in both repos.
- Live checks passed for production robots, root sitemap index, sitemap shard, dev/API noindex headers, production public-page indexability, search `noindex, follow`, and Googlebot song HTML (title, canonical, JSON-LD, H1). The sitemap shard had 222 URLs at verification time.
- Mobile Lighthouse: Home SEO 100, Accessibility 96, Best Practices 96; Song and Artist SEO, Accessibility and Best Practices 100. Full HTML/JSON reports are in `lighthouse/`.
- Mobile Fast 3G/4× CPU traces: Home LCP 898 ms / CLS 0.07; Song 2,332 ms / CLS 0.01; Artist 2,179 ms / CLS 0.00. INP and the Lighthouse Performance score were not available from the connected audit tool; the observed LCP/CLS values meet the checklist thresholds.

## Route differences and remaining checks

- This app has no public album, playlist, genre/language hub, or about route. Playlists are owner-only; browse filters live in search, which is noindex. Those route types were not invented or added to the sitemap. The actual song URL is `/t/{id}` and artist URL is `/artist/{key}`; there are no legacy slug URLs to redirect, so the requested slug-based 301 check does not apply.
- The checklist’s removed-song live curl needs a known removed production ID; none is exposed in the public catalogue, so that specific live sample was not run. The 410 handling is implemented and typechecked.
- Rich Results Test/Search Console submission and Lighthouse’s separate Performance score remain unverified. Organization `sameAs` links were not added because no human-supplied social URLs were provided.
- `https://listengeet.com` currently redirects to `https://www.listengeet.com`, while metadata canonicals and sitemap URLs use the apex host. Cloudflare/Vercel domain configuration needs a human decision and change so redirects and canonicals agree.

## Commits

- Development: `146cd61` (`listengeet/geet-dev`, `main`)
- Production: `69a7985` (`listengeet/geet`, `main`)
