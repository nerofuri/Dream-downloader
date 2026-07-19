import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// Served from https://nerofuri.github.io/Dream-downloader/ on GitHub Pages,
// so assets must resolve under that sub-path. Override with BASE_PATH if the
// repo is ever renamed or hosted elsewhere.
// https://vite.dev/config/
export default defineConfig({
  base: process.env.BASE_PATH ?? "/Dream-downloader/",
  plugins: [react()],
});
