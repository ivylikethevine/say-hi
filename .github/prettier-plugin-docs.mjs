// Prettier's own Markdown parser with a preprocess step that writes the
// generated parts of a doc before it is formatted: each `## Contents` list,
// from the page's `##` and `###` headings, the `## Every setting` table, from
// scripts/settings' rows, and the `## Every command` sections, from
// common/flags and docs/tapes/usage. `prettier --write --plugin
// ./.github/prettier-plugin-docs.mjs` writes them, and the lint gate's
// `--check` with the same flag fails a doc whose generated part is stale, so a
// new heading, setting, or flag needs no edit of the doc. .prettierrc.yaml
// does not name the plugin: that file is kept byte-identical across repos.
//
// The JSDoc types are checked: the lint group runs `tsc -p .github/typecheck`
// over this file, against prettier's own declarations.
import { readFileSync } from "node:fs";
import { parsers as markdownParsers } from "prettier/plugins/markdown";

const builtin = markdownParsers.markdown;

// The anchor the published site gives a heading: links reduced to their
// text, `*` and backticks dropped, lowercased, anything but [a-z0-9 _-]
// dropped, spaces to `-` - so ` - ` between words is `--`.
/** @param {string} text */
function anchor(text) {
  return text
    .replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/[*`]/g, "")
    .replace(/[A-Z]/g, (c) => c.toLowerCase())
    .replace(/[^a-z0-9 _-]/g, "")
    .trim()
    .replace(/ /g, "-");
}

// A heading's ATX level and text, or null; a fenced block's lines are its
// content, not the page's structure.
/** @typedef {{ line: number, level: number, text: string }} Heading */
/**
 * @param {string[]} lines
 * @returns {Heading[]}
 */
function headings(lines) {
  /** @type {Heading[]} */
  const out = [];
  /** @type {string | null} */
  let fence = null;
  lines.forEach((line, i) => {
    const f = line.match(/^ {0,3}(`{3,}|~{3,})/);
    if (f) {
      if (fence === null) fence = f[1][0];
      else if (f[1][0] === fence) fence = null;
      return;
    }
    if (fence !== null) return;
    const h = line.match(/^(#{1,6}) +(.*?)(?: +#+)? *$/);
    if (h) out.push({ line: i, level: h[1].length, text: h[2] });
  });
  return out;
}

/** @param {string} text */
function writeContents(text) {
  const lines = text.split("\n");
  const heads = headings(lines);
  const at = heads.findIndex((h) => h.level === 2 && h.text === "Contents");
  if (at < 0) return text;
  const list = heads
    .filter((h, i) => i !== at && (h.level === 2 || h.level === 3))
    .map((h) => {
      const label = h.text.replace(/\[([^\]]*)\]\([^)]*\)/g, "$1");
      return `${h.level === 3 ? "  " : ""}- [${label}](#${anchor(h.text)})`;
    });
  // the list is what follows the heading, blank lines and list items; text
  // after it stays
  let end = heads[at].line + 1;
  while (end < lines.length && /^(\s*$|\s*[-*+] )/.test(lines[end])) end++;
  lines.splice(heads[at].line + 1, end - heads[at].line - 1, "", ...list, "");
  return lines.join("\n");
}

// The table under `## Every setting` whose header starts `| variable`, one
// line a row of scripts/settings: <section> | <name> | <default> | ... |
// <what it does>, its section giving the "set by" cell. <what it does> is
// the sixth column and the last.
/** @param {string} text */
function writeSettings(text) {
  const lines = text.split("\n");
  const at = lines.indexOf("## Every setting");
  if (at < 0) return text;
  let start = at + 1;
  while (start < lines.length && !/^\| *variable *\|/.test(lines[start])) {
    if (/^## /.test(lines[start])) return text;
    start++;
  }
  if (start === lines.length) return text;
  /** @type {string[][]} */
  let rows;
  try {
    rows = tableRows("../scripts/settings", " | ");
  } catch {
    return text;
  }
  const table = rows.map((c) => {
    const by = c[0] === "preset" ? "a preset, or you" : "you";
    return `| \`${c[1]}\` | ${c[2]} | ${by} | ${c.slice(5).join(" | ")} |`;
  });
  let end = start;
  while (end < lines.length && lines[end].startsWith("|")) end++;
  lines.splice(
    start,
    end - start,
    "| variable | default | set by | what it does |",
    "| --- | --- | --- | --- |",
    ...table,
  );
  return lines.join("\n");
}

// The rows of a table file, comments and blanks left out.
/**
 * @param {string} path
 * @param {string} [sep]
 */
function tableRows(path, sep = "|") {
  return readFileSync(new URL(path, import.meta.url), "utf8")
    .split("\n")
    .filter((l) => l && !l.startsWith("#"))
    .map((l) => l.split(sep));
}

// Prose from a table cell: nothing in it reads as markup.
/** @param {string} text */
function plain(text) {
  return text.replace(/[\\`*_<>[\]]/g, "\\$&");
}

const usageImages = "https://ivylikethevine.github.io/say-hi/docs/tapes";
// what a row's <needs> adds to its section; `scripts` is USAGE.md's rule, and
// `-` (works in a session too) is listed once above the sections
/** @type {Record<string, string>} */
const usageNeeds = {
  git: "Needs a git checkout, which a package is not.",
};

// Everything under `## Every command` up to the next `##`: a section per row of
// common/flags, with docs/tapes/usage's examples as images docs/tapes/usage.sh
// renders and pages.yml serves. A flag either file lacks is an error, so a new
// flag cannot pass the lint gate without an example row.
/** @param {string} text */
function writeUsage(text) {
  const lines = text.split("\n");
  const at = lines.indexOf("## Every command");
  if (at < 0) return text;
  let end = at + 1;
  while (end < lines.length && !/^## /.test(lines[end])) end++;
  // a <flag>=<word> row is a completion word, no flag of its own
  const flags = tableRows("../common/flags").filter((f) => !f[0].includes("="));
  /** @type {Map<string, string[]>} */
  const examples = new Map();
  let last = "";
  for (const [flag, example = ""] of tableRows("../docs/tapes/usage")) {
    if (!flags.some((f) => f[0] === flag))
      throw new Error(`docs/tapes/usage: ${flag} is not a row of common/flags`);
    // usage.sh numbers a flag's images by counting adjacent rows
    if (flag !== last && examples.has(flag))
      throw new Error(`docs/tapes/usage: ${flag}'s rows are not together`);
    const list = examples.get(flag) ?? [];
    examples.set(flag, list);
    list.push(example);
    last = flag;
  }
  const anywhere = flags.filter((f) => f[2] === "-").map((f) => `\`${f[0]}\``);
  const out = [
    "",
    `These work inside a session too: ${anywhere.join(", ")}. The rest need the checkout's \`scripts/\`.`,
    "",
  ];
  for (const [flag, arg, needs, , , help] of flags) {
    const rows = examples.get(flag);
    if (!rows)
      throw new Error(`docs/tapes/usage has no row for ${flag} (common/flags)`);
    out.push(
      `### \`hi ${flag}\``,
      "",
      `\`hi ${flag}${arg ? ` ${arg}` : ""}\`: ${plain(help)}. ${usageNeeds[needs] ?? ""}`.trimEnd(),
      "",
    );
    rows.forEach((example, i) => {
      // `-#<anchor>`: no image, the tour's story at <anchor> instead
      if (example.startsWith("-#")) {
        out.push(
          `It changes how a connect runs, which [the tour's story](GETTING-STARTED.md${example.slice(1)}) shows.`,
          "",
        );
        return;
      }
      // `-`: nothing of its own to show
      if (example === "-") return;
      const cmd = `hi ${flag}${example ? ` ${example}` : ""}`;
      const slug = flag.slice(2) + (i ? `-${i + 1}` : "");
      out.push(`![${plain(cmd)}](${usageImages}/usage-${slug}.svg)`, "");
    });
  }
  lines.splice(at + 1, end - at - 1, ...out);
  return lines.join("\n");
}

/** @type {NonNullable<import("prettier").Plugin["parsers"]>} */
export const parsers = {
  markdown: {
    ...builtin,
    preprocess(text, options) {
      // the built-in preprocess returns its text at once, where prettier's
      // type allows a promise of it
      const pre = builtin.preprocess
        ? /** @type {string} */ (builtin.preprocess(text, options))
        : text;
      return writeSettings(writeContents(writeUsage(pre)));
    },
  },
};
