import { readFileSync, writeFileSync } from "node:fs";
import { cpSync, existsSync, mkdirSync, rmSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { execSync } from "node:child_process";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const serverRoot = resolve(root, "..");
const repoRoot = resolve(serverRoot, "..");
const launcherPublic = join(repoRoot, "launcher/public");
const launcherFonts = join(repoRoot, "launcher/public/fonts");

function run(cmd, cwd) {
  execSync(cmd, { cwd, stdio: "inherit", shell: true });
}

const sharedFonts = join(root, "webviews/shared/src/fonts");
mkdirSync(sharedFonts, { recursive: true });
cpSync(
  join(launcherFonts, "Proxima Nova Regular.woff2"),
  join(sharedFonts, "proxima-nova-regular.woff2")
);
cpSync(
  join(launcherFonts, "Proxima Nova Semibold.woff2"),
  join(sharedFonts, "proxima-nova-semibold.woff2")
);

if (!existsSync(join(root, "node_modules"))) {
  run("npm install", root);
}

const uiDir = join(root, "webviews/ui");
const uiOut = join(serverRoot, "scriptfiles/cef/ui");
const assetsDir = join(uiDir, "public/assets");

mkdirSync(assetsDir, { recursive: true });
cpSync(join(launcherPublic, "warzone-logo.png"), join(assetsDir, "warzone-logo.png"));
cpSync(join(launcherPublic, "warzone-bg.jpg"), join(assetsDir, "warzone-bg.jpg"));

run("npm run build --prefix webviews/ui", root);

rmSync(uiOut, { recursive: true, force: true });
mkdirSync(uiOut, { recursive: true });
cpSync(join(uiDir, "dist"), uiOut, { recursive: true });

patchIndex(join(uiOut, "index.html"), "Warzone UI");
console.log("cef build copied to scriptfiles/cef/ui");

function patchIndex(indexPath, title) {
  const html = readFileSync(indexPath, "utf8");

  const scriptMatch = html.match(/src="(\.\/assets\/index[^"]+\.js)"/);
  const scriptSrc = scriptMatch?.[1] ?? "./assets/index.js";
  const cssMatch = html.match(/href="(\.\/assets\/[^"]+\.css)"/);
  const cssHref = cssMatch?.[1] ?? "./assets/style.css";

  writeFileSync(
    indexPath,
    `<!doctype html>
<html lang="es">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>${title}</title>
    <style>html,body,#root{margin:0;width:100%;height:100%;background:transparent;color:#f5f5dc;overflow:hidden}#root[data-view="auth"],#root[data-view="blank"]{background:#0a0c0a}</style>
    <link rel="stylesheet" href="${cssHref}">
  </head>
  <body>
    <div id="root" data-view="blank"></div>
    <script defer src="${scriptSrc}"></script>
  </body>
</html>
`
  );
}
