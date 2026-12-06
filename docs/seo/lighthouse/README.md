# Mobile Lighthouse and performance checks

Captured against the live production site on 2026-12-06. The HTML and JSON files are the full Lighthouse audit output for each route.

| Route | SEO | Accessibility | Best Practices | LCP (Fast 3G, 4× CPU) | CLS |
| --- | ---: | ---: | ---: | ---: | ---: |
| Home | 100 | 96 | 96 | 898 ms | 0.07 |
| Song `/t/02f37023-fac6-4da6-a347-c719494a3735` | 100 | 100 | 100 | 2,332 ms | 0.01 |
| Artist `/artist/arjan%20dhillon` | 100 | 100 | 100 | 2,179 ms | 0.00 |

The connected Lighthouse audit does not include its Performance category. Performance trace data showed no CrUX field data, so INP remains unmeasured. Home had one touch-target warning and a browser hydration console error; the audited category scores remain above 90. Album routes do not exist in this app.
