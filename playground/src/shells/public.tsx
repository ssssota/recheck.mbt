import type { ShellProps } from "@pracht/core";
import "./global.css";
import styles from "./public.module.css";

export function Shell({ children }: ShellProps) {
  return <>
    <header class={styles.header}><nav class={styles.nav}>
      <strong><b>.*</b> recheck<span>.mbt</span></strong>
      <a href="https://github.com/ssssota/recheck.mbt">GitHub ↗</a>
    </nav></header>
    <main class={styles.main}>{children}</main>
  </>;
}

export function head() {
  return {
    lang: "ja",
    meta: [{ content: "width=device-width, initial-scale=1", name: "viewport" }],
    title: "Regex Playground · recheck.mbt",
  };
}
