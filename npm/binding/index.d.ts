export interface Spot {
  /** Zero-based UTF-16 offsets into the pattern. The end is exclusive. */
  start: number;
  end: number;
  temperature: "hot" | "warm" | "cold";
}

type Summary = { summary: string; isFuzz: false };
export type SafeComplexity = Summary & { type: "constant" | "linear" };
export type VulnerableComplexity = Summary & (
  | { type: "polynomial"; degree: number }
  | { type: "exponential" }
);
export type Complexity = SafeComplexity | VulnerableComplexity;
export type UnitMode = "utf16" | "utf16-code-point";

interface Base {
  source: string;
  flags: string;
  dialect: { name: "javascript" };
  upperBound: { complexity: Complexity; hotspot: Spot[] } | null;
  refutedAttacks: [];
}

export type Diagnostics = Base & (
  | {
      status: "unknown";
      checker: "automaton" | null;
      unitMode: UnitMode | null;
      error: { kind: "invalid" | "unsupported"; message: string };
    }
  | ({
      checker: "automaton";
      unitMode: UnitMode;
    } & (
      | { status: "safe"; complexity: SafeComplexity }
      | {
          status: "vulnerable";
          complexity: VulnerableComplexity;
          hotspot: Spot[];
          runtimeAttack: null;
        }
    ))
);

/** Pass the pattern source without slash delimiters. */
export function check(source: string, flags?: string): Diagnostics;
