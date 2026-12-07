import { existsSync } from "node:fs";
import path from "node:path";

import { CACHE_DIR, embedQuery, loadEmbedder, readIndex, search } from "./lib.mjs";

function parseArgs(argv) {
  const args = { limit: 5 };
  for (let i = 0; i < argv.length; i += 2) {
    const key = argv[i].replace(/^--/, "");
    if (key === "query" || key === "source" || key === "limit") args[key] = argv[i + 1];
  }
  return args;
}

const { query, source, limit } = parseArgs(process.argv.slice(2));
if (!query) {
  console.error("usage: node tools/rag/query.mjs --query <text> [--source project|roblox] [--limit n]");
  process.exit(1);
}
if (!existsSync(path.join(CACHE_DIR, "index.json"))) {
  console.log("RAG index missing. Run npm run rag:index first.");
  process.exit(1);
}

const index = readIndex(CACHE_DIR);
const embedder = await loadEmbedder();
const hits = search(index, await embedQuery(embedder, query), { source, limit: Number(limit) });
for (const hit of hits) {
  console.log(`[${hit.record.source}] ${hit.record.path}`);
  console.log(`    ${hit.record.text.slice(0, 400).replaceAll(/\r?\n/g, " ")}`);
}
