import { createCheck, options } from "./runtime.js";

const response = await fetch(new URL("./dist/binding.wasm", import.meta.url));
if (!response.ok) {
  throw new Error(`Failed to load recheck Wasm (HTTP ${response.status})`);
}
const { instance } = await WebAssembly.instantiate(await response.arrayBuffer(), {}, options);
export const check = createCheck(instance);
