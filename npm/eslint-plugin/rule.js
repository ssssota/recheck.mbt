import { check } from "@ssssota/recheck";

export const meta = {
  type: "problem",
  docs: { description: "Detect regular expressions with super-linear backtracking" },
  schema: [],
  messages: {
    vulnerable: "Potential ReDoS: {{complexity}} time complexity.",
  },
};

function staticString(node) {
  if (node?.type === "Literal" && typeof node.value === "string") return node.value;
  if (node?.type === "TemplateLiteral" && node.expressions.length === 0) {
    return node.quasis[0].value.cooked;
  }
}

export function create(context) {
  function inspect(node, pattern, flags) {
    const result = check(pattern, flags);
    if (result.status === "vulnerable") {
      context.report({
        node,
        messageId: "vulnerable",
        data: { complexity: result.complexity.summary },
      });
    }
  }

  function inspectConstructor(node) {
    if (node.callee.type !== "Identifier" || node.callee.name !== "RegExp") return;
    const [source, options] = node.arguments;
    const pattern = staticString(source);
    const flags = options ? staticString(options) : "";
    if (pattern == null || flags == null) return;
    for (let scope = context.sourceCode.getScope(node); scope; scope = scope.upper) {
      if (scope.set.get("RegExp")?.defs.length) return;
    }
    inspect(source, pattern, flags);
  }

  return {
    Literal(node) {
      if (node.regex) inspect(node, node.regex.pattern, node.regex.flags);
    },
    CallExpression: inspectConstructor,
    NewExpression: inspectConstructor,
  };
}
