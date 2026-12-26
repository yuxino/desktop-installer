# Contributing

Use Node.js 22+; normal builds have no package dependencies. Work from source,
not from generated consumer bundles. Preserve individual product identities.

Before submitting:

```sh
npm test
npm run build
npm run preview
npm run test:nsis
git diff --check
```

`test:nsis` requires NSIS 3.11. Set `NSIS_COMPILER` if the executable is not on
PATH. On Windows use the Unicode NSIS build. Windows CI builds every native
preview. Do not execute preview `.exe` files as part of build automation.

For artwork changes, include the high-resolution half-body master, sidebar PNG,
compressed 24-bit BMP, metadata, and generation/source notes. Do not flatten
translated welcome or thanks text into images. Do not add suggestive character
art, third-party characters without permission, or unnecessary decorative text.

For copy changes, keep the 19 locales in `src/languages.json` in sync. Preserve
all NSIS runtime variables. Keep Finish copy short enough for the Run checkbox
and optional link. Check all supported languages at 100%, 150%, and 200% on Windows.
Record which checks were actually performed. A browser preview is not native QA.

For shared releases, bump the package version, update the changelog, and add
English and Chinese notes in `docs/releases/vX.Y.Z.md`. Review the pull request
and its Windows evidence. Squash merge with the title `release: desktop-installer vX.Y.Z (#N)`
to request publication. Ordinary commits, tags, and pull request checks only verify artifacts.

The release job requires newly added notes in the merge and a newer version.
It runs after Windows checks, creates a fresh tag on the reviewed commit and
verifies every draft asset digest before publishing. A conflicting tag or changed
main branch stops the job. Never move an existing tag. App releases are separate.
