declare const plugin: {
  meta: { name: "recheck" };
  rules: {
    "no-redos": {
      meta: { type: "problem"; docs: { description: string }; schema: []; messages: { vulnerable: string } };
      createOnce(context: unknown): Record<string, (node: unknown) => void>;
    };
  };
};
export default plugin;
