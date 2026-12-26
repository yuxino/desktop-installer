"""Assemble previously verified Windows output. Never run an installer here."""
import hashlib
import json
import os
import re
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

root = Path(__file__).resolve().parents[1]
dist = root / "dist"
ui = dist / "windows-ui"
out = root / "release-assets"


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def require(ok, message):
    if not ok:
        raise ValueError(message)


version = read(root / "package.json")["version"]
require(re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version), "Invalid release version")
apps = sorted(p.stem for p in (root / "products").glob("*.json"))
locales = list(read(root / "src/languages.json"))
pages = ("welcome", "directory", "finish")
environment = read(ui / "environment.json")
results = read(ui / "results.json")
require(environment["source"] == os.environ["GITHUB_SHA"], "Wrong Windows revision")
require(environment["run"] == os.environ["GITHUB_RUN_ID"], "Wrong Windows job")
rows = {(r["product"], r["locale"]): r for r in results}
require(len(rows) == len(results) == len(apps) * len(locales), "Incomplete native checks")
require((ui / "index.html").is_file(), "Missing native gallery")
out.mkdir(exist_ok=True)
prefix = "desktop-installer-v" + version
bundles = out / (prefix + "-bundles.zip")
previews = out / (prefix + "-previews.zip")
gallery = out / "windows-installer-screenshots.zip"
with ZipFile(bundles, "w", ZIP_DEFLATED) as b, ZipFile(previews, "w", ZIP_DEFLATED) as p:
    b.writestr("bundles/README.txt", f"Desktop Installer {version} / MIT\n"
               "Offline Tauri 2 NSIS themes. Run node build.mjs in one product directory.\n"
               "For a project-bound loader, use the source sync command.\n"
               f"https://github.com/yuxino/desktop-installer/blob/v{version}/docs/integration.md\n")
    p.writestr("previews/README.txt", "Unsigned UI previews only. No application is installed.\n"
               "Each executable follows Windows language settings. Use /LANGID=2052 for Simplified Chinese.\n")
    for app in apps:
        folder = dist / app
        lock = read(folder / "theme.lock.json")
        require(lock["version"] == version and lock["product"] == app and
                lock["sha256"] == digest(folder / "theme.bundle.br"), f"Wrong bundle for {app}")
        preview_hash = digest(folder / "preview.exe")
        for locale in locales:
            row = rows[app, locale]
            require(row["status"] == "passed" and row["executableSha256"] == preview_hash,
                    f"Preview mismatch for {app}/{locale}")
        for filename in ("theme.bundle.br", "theme.lock.json"):
            b.write(folder / filename, f"bundles/{app}/{filename}")
        b.write(root / "src/consumer.mjs", f"bundles/{app}/build.mjs")
        p.write(folder / "preview.exe", f"previews/{app}-preview.exe")
with ZipFile(gallery, "w", ZIP_DEFLATED) as g:
    for filename in ("environment.json", "results.json", "index.html"):
        g.write(ui / filename, filename)
    for app in apps:
        for locale in locales:
            key = f"{app}-{locale}"
            for page in pages:
                for suffix in (".png", ".controls.json"):
                    filename = f"{key}-{page}{suffix}"
                    g.write(ui / filename, filename)
            g.write(ui / (key + ".bitmap.ini"), key + ".bitmap.ini")
for archive in (bundles, previews, gallery):
    with ZipFile(archive) as z:
        require(z.testzip() is None, f"Bad archive {archive.name}")
        print(f"{archive.name} ({len(z.namelist())} entries)")
(out / "SHA256SUMS.txt").write_bytes("".join(
    f"{digest(f)}  {f.name}\n" for f in (bundles, previews, gallery)).encode("ascii"))
notes = (root / "docs/releases" / f"v{version}.md").read_text(encoding="utf-8")
require(notes.startswith("## English") and "\n## 中文\n" in notes, "Missing release language")
(out / "notes.md").write_bytes(notes.encode("utf-8"))
