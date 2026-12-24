import type { Diagnostics, Spot } from "@ssssota/recheck";
import { useEffect, useState } from "preact/hooks";
import styles from "./home.module.css";

const samples = [
  ["指数時間", "^(a|aa)+$", ""],
  ["多項式時間", "^.*a.*a$", "s"],
  ["線形時間", "^[a-z]+$", "i"],
  ["Unicode", "^(Σ|ς)*$", "iu"],
];

function highlight(source: string, spots: Spot[]) {
  const parts = [];
  let offset = 0;
  for (const { start, end, temperature } of spots) {
    parts.push(source.slice(offset, start));
    parts.push(<mark class={styles[temperature]} title={temperature + " [" + start + ", " + end + ")"}>{source.slice(start, end)}</mark>);
    offset = end;
  }
  return [...parts, source.slice(offset)];
}

function Result({ report }: { report: Diagnostics }) {
  if (report.status === "unknown") return <>
    <h2>{report.error.kind === "invalid" ? "構文エラー" : "解析対象外"}</h2>
    <p>{report.error.message}</p>
  </>;
  const c = report.complexity;
  const safe = report.status === "safe";
  const label = c.type === "polynomial" ? c.degree + " 次の多項式時間" :
    c.type === "exponential" ? "指数時間" : c.type === "linear" ? "線形時間" : "定数時間";
  return <>
    <div class={styles.row}>
      <h2>{label}</h2>
      <span class={safe ? `${styles.badge} ${styles.safe}` : styles.badge}>{safe ? "✓ 安全" : "⚠ ReDoS の可能性"}</span>
    </div>
    <p>{safe ? "解析上、最悪の場合でも計算量は線形以下です。" :
      "入力が長くなると、バックトラッキングによる処理時間が急増する可能性があります。"}</p>
    {report.status === "vulnerable" && <>
      <h3>ホットスポット</h3>
      <div class={styles.trace}><code>{highlight(report.source, report.hotspot)}</code></div>
      <div class={styles.legend}><span>解析上の負荷</span><mark class={styles.hot}>高</mark><mark class={styles.warm}>中</mark><mark class={styles.cold}>低</mark></div>
    </>}
  </>;
}

export function Component() {
  const [source, setSource] = useState(samples[0][1]);
  const [flags, setFlags] = useState("");
  const [retry, setRetry] = useState(0);
  const [result, setResult] = useState<Diagnostics | string | null>(null);
  useEffect(() => {
    setResult(null);
    let worker: Worker | undefined;
    const delay = setTimeout(() => {
      const finish = (value: Diagnostics | string) => {
        clearTimeout(timeout);
        worker?.terminate();
        setResult(value);
      };
      try {
        worker = new Worker(new URL("../analyze.ts", import.meta.url), { type: "module" });
        worker.onmessage = e => finish(e.data);
        worker.onerror = () => finish("解析に失敗しました。通信状況とブラウザーの Wasm GC 対応をご確認ください。");
        worker.postMessage({ source, flags });
      } catch {
        finish("解析用の Worker を起動できませんでした。");
      }
    }, 250);
    const timeout = setTimeout(() => {
      worker?.terminate();
      setResult("解析時間の上限に達しました。式を短くしてお試しください。");
    }, 10000);
    return () => {
      clearTimeout(delay);
      clearTimeout(timeout);
      worker?.terminate();
    };
  }, [source, flags, retry]);

  return <div class={styles.page}>
    <h1>Regex Playground<span>.</span></h1>
    <p>正規表現の計算量を解析し、ReDoS のリスクを確認できます。</p>
    <section class={styles.editor}>
      <div class={styles.row}><label for="pattern">正規表現</label><small>ECMAScript</small></div>
      <div class={styles.input}>
        /<input id="pattern" spellcheck={false} autoComplete="off" value={source}
          onInput={e => setSource(e.currentTarget.value)} placeholder="pattern" />/
        <input aria-label="フラグ" spellcheck={false} autoComplete="off" value={flags}
          onInput={e => setFlags(e.currentTarget.value)} placeholder="flags" />
      </div>
      <div class={styles.examples}>例
        {samples.map(([name, pattern, options]) =>
          <button key={name} aria-pressed={source === pattern && flags === options}
            onClick={() => { setSource(pattern); setFlags(options); }}>{name}</button>)}
      </div>
    </section>
    <section class={styles.output} aria-live="polite">
      <div class={styles.caption}>解析結果</div>
      {result === null ? <p>解析中…</p> : typeof result === "string" ?
        <p>{result} <button onClick={() => setRetry(retry + 1)}>再試行</button></p> :
        <>
          <Result report={result} />
          <details><summary>診断 JSON</summary><pre>{JSON.stringify(result, null, 2)}</pre></details>
        </>}
    </section>
    <footer>Wasm GC · 解析はブラウザー内で完結します。入力した式は送信されません。</footer>
  </div>;
}
