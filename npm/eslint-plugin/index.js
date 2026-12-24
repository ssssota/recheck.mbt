import { create, meta } from "./rule.js";

const plugin = {
  meta: { name: "@ssssota/eslint-plugin-recheck" },
  rules: { "no-redos": { meta, create } },
};

plugin.configs = {
  recommended: {
    name: "recheck/recommended",
    plugins: { recheck: plugin },
    rules: { "recheck/no-redos": "error" },
  },
};

export default plugin;
