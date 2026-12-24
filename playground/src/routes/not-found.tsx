import styles from "./not-found.module.css";

export function head() {
  return {
    title: "Page not found",
    meta: [{ content: "noindex", name: "robots" }],
  };
}

export function Component() {
  return (
    <section class={styles.page}>
      <p class={styles.status}>404</p>
      <h1>Page not found.</h1>
      <p class={styles.message}>
        The page you asked for does not exist. It may have moved, or the link may be wrong.
      </p>
      {/* A plain anchor keeps this page independent of the route table.
          Use a typed <Link> once you want client-side navigation. */}
      <a href={import.meta.env.BASE_URL}>Back to home</a>
    </section>
  );
}
