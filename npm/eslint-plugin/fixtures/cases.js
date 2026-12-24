export const literal = /^.*a.*a$/s;
export const call = RegExp("^(a|A)*$", "i");
export const constructed = new RegExp(`^.*a.*a$`);
export const safe = /^abc$/;
export const invalid = RegExp("[");
export const dynamic = (flags) => RegExp("^.*a.*a$", flags);
export const shadowed = (RegExp) => new RegExp("^.*a.*a$");
export const interpolated = (s) => RegExp(`^.*a.*a${s}$`);
