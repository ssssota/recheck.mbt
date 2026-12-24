export const options = {
  builtins: ["js-string"],
  importedStringConstants: "_",
};

export function createCheck({ exports: { checkJson } }) {
  return function check(source, flags = "") {
    if (typeof source !== "string" || typeof flags !== "string") {
      throw new TypeError("Expected source and flags to be strings");
    }
    return JSON.parse(checkJson(source, flags));
  };
}
