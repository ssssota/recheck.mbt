import { defineConfig, loadEnv } from "vite";
import { pracht } from "@pracht/vite-plugin";
import { staticAdapter } from "@pracht/adapter-static";

export default defineConfig(({ mode }) => {
  const { PAGES_BASE_PATH = "" } = loadEnv(mode, ".", "PAGES_");
  return {
    base: PAGES_BASE_PATH.replace(/\/?$/, "/"),
    worker: { format: "es" },
    plugins: [pracht({ adapter: staticAdapter() })],
  };
});
