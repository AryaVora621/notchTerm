# notchTerm landing site

A static install-guide page for notchTerm.

## Local preview

```sh
cd site
npx serve public
```

## Deploy to Vercel

```sh
cd site
vercel
```

Vercel detects this as a static project via `vercel.json` (`outputDirectory: public`),
no build step required. Set the project root to `site/` when linking the repo in the
Vercel dashboard.
