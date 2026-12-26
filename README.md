# Desktop Installer

**English** · [简体中文](README.zh-CN.md)

Desktop Installer keeps the layout, translations and character artwork for **Tauri 2 and NSIS** Windows installers in one place.
It includes themes for Kiri, Mimi, Viva and Tick. Each app ships one NSIS installer per CPU architecture.
The installer follows the Windows display language and falls back to English if it doesn't match one of the [19 supported languages](src/languages.json).

<img src="docs/layout.zh-Hans.png" width="640" alt="Preview of Mimi’s installation complete page in Simplified Chinese">

*Version 2.3.0 layout preview in Simplified Chinese. The installer source defines the text, artwork and control positions. Windows draws the system buttons.*

<a name="本地预览"></a>

## Preview locally

Use Node.js 22 or later. There are no npm dependencies to install.

```sh
git clone https://github.com/yuxino/desktop-installer.git
cd desktop-installer
npm run build
npm run preview
```

Open `dist/preview.html` to switch between apps, languages and installer pages.
Compiling the native previews requires NSIS 3.11.

```sh
npm run test:nsis
```

Each app gets one multilingual preview at `dist/<id>/preview.exe`. The preview contains no application payload.
For example, run `dist\mimi\preview.exe /LANGID=2052` to see Mimi in Simplified Chinese.
The preview uses sample paths. Tauri handles installation, upgrades and uninstallation in the actual app.

<a name="接入应用"></a>

## Integrate an app

Follow the [integration guide](docs/integration.md) to add a product profile and artwork.
Then sync the theme to your Tauri project.

```sh
node scripts/sync.mjs --project ../my-app --product my-app
```

To sync all registered apps, use the root directory that contains their repositories.

```sh
npm run sync -- --root ../
```

Check the generated files with `npm run sync -- --root ../ --check`.
Commit them in each app's repository and rebuild the app to include the new theme in its installer.
On pushes to `main` and every Monday, GitHub Actions checks each app's pinned theme version and language list and reports any differences.

<a name="文档与许可"></a>

## Documentation and license

[Architecture](docs/architecture.md) · [Artwork](docs/artwork.md) · [Contributing](CONTRIBUTING.md)

The [MIT license](LICENSE) covers the code, templates and character artwork.
The artwork was generated with AI using each app's existing character as a reference.
