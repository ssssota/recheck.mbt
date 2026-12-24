import { create, meta } from "./rule.js";

export default {
  meta: { name: "recheck" },
  rules: { "no-redos": { meta, createOnce: create } },
};
