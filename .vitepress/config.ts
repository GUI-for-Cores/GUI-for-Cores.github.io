import { existsSync } from "node:fs";
import { resolve } from "node:path";
import { defineConfig } from "vitepress";
import { shared } from "./shared";
import { en } from "./en";
import { zh } from "./zh";

export default defineConfig({
  ...shared,
  // Pages checks out Plugin-Hub here. Local checkouts can sit side by side.
  vite: {
    resolve: {
      alias: {
        "/Plugin-Hub": resolve(existsSync("Plugin-Hub") ? "Plugin-Hub" : "../Plugin-Hub"),
      },
    },
  },
  locales: {
    root: { label: "English", ...en },
    zh: { label: "简体中文", ...zh },
  },
});
