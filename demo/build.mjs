import { createRequire } from "node:module";
import { resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const [id, checkout] = process.argv.slice(2);
if (!["gfc", "gfs"].includes(id) || !checkout) {
  throw new Error("Usage: node demo/build.mjs <gfc|gfs> <app checkout>");
}

const root = resolve(checkout, "frontend");
const here = (file) => fileURLToPath(new URL(file, import.meta.url));
// Use the app's Vite version, plugins and product metadata.
const require = createRequire(resolve(root, "package.json"));
const { build } = await import(pathToFileURL(require.resolve("vite")));

await build({
  root,
  resolve: {
    alias: [
      { find: /^@\/bridge$/, replacement: here("./bridge.js") },
      { find: /^@\/api\/kernel$/, replacement: here("./kernel.js") },
    ],
  },
  plugins: [
    {
      name: "docs-demo",
      transformIndexHtml: {
        order: "pre",
        handler(html) {
          // The desktop entry checks for WebView IPC before showing the app.
          return html.replace(
            /<body>[\s\S]*?<\/body>/,
            `<body>
    <div id="app"></div>
    <script type="module" src="/src/main.ts"></script>
  </body>`,
          );
        },
      },
    },
  ],
  build: {
    outDir: here(`../.vitepress/dist/apps/${id}`),
    emptyOutDir: true,
  },
});
