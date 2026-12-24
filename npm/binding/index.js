import { readFileSync } from "node:fs";
import { createCheck, options } from "./runtime.js";

const bytes = readFileSync(new URL("./dist/binding.wasm", import.meta.url));
const wasm = new WebAssembly.Module(bytes, options);
export const check = createCheck(new WebAssembly.Instance(wasm, {}));
