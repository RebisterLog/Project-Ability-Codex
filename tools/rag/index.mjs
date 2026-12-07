import { readdirSync, readFileSync, statSync, writeFileSync, existsSync } from "node:fs";
import path from "node:path";

import {
  CACHE_DIR,
  ROOT,
  chunkDocuments,
  embedPassages,
  loadEmbedder,
  writeIndex,
} from "./lib.mjs";

const ROBLOX_URL = "https://create.roblox.com/docs/llms-full.txt";
const SNAPSHOT = path.join(CACHE_DIR, "llms-full.txt");
const MAX_AGE_MS = 7 * 24 * 60 * 60 * 1000;
const BATCH_SIZE = 32;

function markdownFiles(dir) {
  if (!existsSync(dir)) return [];
  const result = [];
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) result.push(...markdownFiles(full));
    else if (entry.name.endsWith(".md")) result.push(full);
  }
  return result;
}

function projectDocuments() {
  const files = [
    ...markdownFiles(path.join(ROOT, "obsidian")),
    ...markdownFiles(path.join(ROOT, "docs")),
    path.join(ROOT, "AGENTS.md"),
    path.join(ROOT, "README.md"),
  ];
  return files.map((file) => {
    const text = readFileSync(file, "utf8");
    const heading = /^#\s+(.+)$/m.exec(text);
    return {
      source: "project",
      path: path.relative(ROOT, file).replaceAll("\\", "/"),
      title: heading ? heading[1].trim() : path.basename(file, ".md"),
      text,
    };
  });
}

async function snapshotDocuments() {
  const fresh = existsSync(SNAPSHOT) && Date.now() - statSync(SNAPSHOT).mtimeMs < MAX_AGE_MS;
  if (!fresh) {
    const headers = existsSync(SNAPSHOT)
      ? { "If-Modified-Since": statSync(SNAPSHOT).mtime.toUTCString() }
      : {};
    const response = await fetch(ROBLOX_URL, { headers });
    if (response.status === 200) {
      const text = await response.text();
      const { mkdirSync } = await import("node:fs");
      mkdirSync(CACHE_DIR, { recursive: true });
      writeFileSync(SNAPSHOT, text);
    } else if (response.status !== 304) {
      throw new Error(`Roblox docs fetch failed: HTTP ${response.status}`);
    }
  }
  const text = readFileSync(SNAPSHOT, "utf8");
  const pattern = /<document url="([^"]+)" title="([^"]+)">([\s\S]*?)<\/document>/g;
  const documents = [];
  for (const match of text.matchAll(pattern)) {
    documents.push({
      source: "roblox",
      path: `https://create.roblox.com${match[1]}`,
      title: match[2],
      text: match[3],
    });
  }
  return documents;
}

const documents = [...projectDocuments(), ...(await snapshotDocuments())];
const records = chunkDocuments(documents);
const embedder = await loadEmbedder();
const vectors = new Float32Array(records.length * 384);
for (let start = 0; start < records.length; start += BATCH_SIZE) {
  const batch = records.slice(start, start + BATCH_SIZE);
  vectors.set(await embedPassages(embedder, batch.map((record) => record.text)), start * 384);
  console.log(`embedded ${Math.min(start + BATCH_SIZE, records.length)}/${records.length}`);
}
writeIndex({ version: 1, builtAt: new Date().toISOString(), records, vectors });
for (const source of ["project", "roblox"]) {
  console.log(`${source}: ${records.filter((record) => record.source === source).length} chunks`);
}
