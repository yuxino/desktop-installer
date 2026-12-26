# Changelog

## 2.3.0 — Unreleased

- Anchor the four original portraits at the bottom of a tinted sidebar. Add a product-specific mark and shorten welcome and first-run copy.
- Keep the native path editor, disk space indicators, shortcut and launch options. Mirror layout for Arabic.
- Ship 19 languages in one NSIS executable per target. Keep the old maintenance key for Tauri CLI 2.11 and include its corrected name and the close-permission message for 2.12.
- Exercise all locales through one payload-free preview executable per app. Show the three main pages in the offline layout preview.
- Report app version and language drift in read-only CI checks. Application builds stay offline.
- No changes to WiX settings, application releases, update keys, or endpoints.

## 2.2.0 — Source only

- Expand the four active profiles to seven languages and exercise the native previews in Windows CI.

## 2.1.2 — 2026-09-13

- Use each application's existing character ICO for native preview executables and title bars.
- Require an explicit preview icon, verify copied asset hashes, and keep the six-file production bundle unchanged.
- Resolve consumer preview icons from the app's own Windows installer configuration.

## 2.1.1 — 2026-09-13

- Emit BOM-free custom language files for Tauri, which adds its own UTF-8 BOM; compile native fixtures through that same rewrite to catch packaging regressions.
- Exercise all 18 native Windows previews in CI and capture welcome, directory, and finish pages.
- Export a self-contained screenshot gallery, control geometry, DPI, and executable hashes.
- Resample portraits to the actual native control size with GDI+ instead of STATIC's aliased stretch.
- Use standard Windows UI fonts for English, Simplified Chinese, and Japanese.
- Match native localized captions in preview executables while keeping their payload empty.

## 2.1.0 — 2026-09-12

- Refine welcome/finish spacing with shared native and preview geometry.
- Group Open and desktop-shortcut options, shorten copy, and use one quieter Star link.
- Remove repeated sidebar wordmarks while preserving all six character masters.
- Match the full native Finish page in previews, including the shortcut checkbox.
- Localize the preview controls and provide separate English / Chinese / Japanese screenshots.
- Preserve native install/update actions, existing page hooks, and reboot layout.

## 2.0.0 — 2026-09-12

First standalone source repository, replacing the duplicated v1 installer themes.

- Shared Tauri 2 / NSIS presentation with six distinct half-body illustrations.
- English, Simplified Chinese, and Japanese welcome, thanks, and maintenance text.
- Optional native Finish-page GitHub link; no automatic browser launch.
- Lossless full-color 4x sidebars; no generic corner logo or slogan.
- Offline bundles with size/hash validation, synchronized integration, and previews.
- Compilation fixtures for all products and languages. Windows runtime layout and
  application installation/update acceptance must still be checked separately.
