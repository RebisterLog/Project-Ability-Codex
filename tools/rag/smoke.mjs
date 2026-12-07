import assert from "node:assert/strict";
import { readFile, mkdtemp, rm } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import {
  CACHE_DIR,
  chunkDocuments,
  writeIndex,
  readIndex,
  search,
  embedQuery,
  loadEmbedder,
  formatToolError,
} from "./lib.mjs";

const unitOnly = process.argv.includes("--unit");
const passed = [];
const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT_DIR = path.dirname(path.dirname(HERE));

async function checkAsync(name, fn) {
  await fn();
  passed.push(name);
  console.log(`PASS ${name}`);
}

if (unitOnly) {
  await checkAsync("chunkDocuments splits long markdown and keeps context", async () => {
    const chunks = chunkDocuments([
      {
        source: "project",
        path: "obsidian/note.md",
        title: "Note",
        text: `intro\n# Heading\n${"x".repeat(2500)}`,
      },
    ]);
    assert.ok(chunks.length >= 3, `expected at least 3 chunks, got ${chunks.length}`);
    assert.ok(chunks.some((chunk) => chunk.text.includes("Heading")), "chunk lost its heading prefix");
    for (const chunk of chunks) {
      assert.ok(chunk.text.includes("obsidian/note.md"), "chunk lost its path prefix");
      assert.ok(chunk.text.length <= 1100, `chunk too long: ${chunk.text.length}`);
    }
  });

  await checkAsync("index round-trip and source-filtered search", async () => {
    const dir = await mkdtemp(path.join(os.tmpdir(), "pac-rag-smoke-"));
    try {
      const index = {
        version: 1,
        builtAt: "2026-12-07T00:00:00Z",
        records: [
          { id: "a", source: "project", path: "obsidian/a.md", title: "A", heading: "", text: "a" },
          { id: "b", source: "roblox", path: "https://create.roblox.com/docs/a.md", title: "B", heading: "", text: "b" },
        ],
        vectors: Float32Array.of(1, 0, 0, 0, 1, 0),
      };
      writeIndex(index, dir);
      const loaded = readIndex(dir);
      assert.equal(loaded.records.length, 2);
      assert.deepEqual(Array.from(loaded.vectors), [1, 0, 0, 0, 1, 0]);
      const hits = search(loaded, Float32Array.of(1, 0, 0), { source: "project", limit: 2 });
      assert.equal(hits.length, 1);
      assert.equal(hits[0].record.id, "a");
    } finally {
      await rm(dir, { recursive: true, force: true });
    }
  });

  await checkAsync("embedder is pinned to q8 passages", async () => {
    const source = await readFile(path.join(HERE, "lib.mjs"), "utf8");
    assert.ok(source.includes('dtype: "q8"'), "q8 dtype not pinned");
    assert.ok(source.includes("passage: "), "E5 passage prefix missing");
  });

  await checkAsync("plugin invokes node, not the OpenCode executable", async () => {
    const source = await readFile(path.join(ROOT_DIR, ".opencode/plugins/rag.js"), "utf8");
    assert.ok(source.includes('run("node", args'), "plugin does not invoke node explicitly");
    assert.ok(!source.includes("process.execPath"), "plugin uses process.execPath (OpenCode binary in server)");
  });

  await checkAsync("tool error keeps CLI stdout guidance", async () => {
    const message = formatToolError({
      stdout: "RAG index missing. Run npm run rag:index first.\n",
      stderr: "",
      message: "Command failed: node query.mjs",
    });
    assert.ok(message.includes("RAG index missing. Run npm run rag:index first."), "stdout guidance was discarded");
    assert.ok(!message.includes("Command failed: node"), "generic command failure masked the guidance");
  });

  console.log(`unit smoke: ${passed.length}/5 passed`);
} else {
  const embedder = await loadEmbedder();
  const index = readIndex(CACHE_DIR);

  await checkAsync("project docs are indexed", async () => {
    const hits = search(index, await embedQuery(embedder, "AttackHook"), { source: "project", limit: 5 });
    assert.ok(
      hits.some((hit) => hit.record.path.startsWith("obsidian/")),
      "no obsidian record among AttackHook hits",
    );
  });

  await checkAsync("Roblox docs are indexed with absolute URLs", async () => {
    const hits = search(index, await embedQuery(embedder, "CFrame"), { source: "roblox", limit: 5 });
    assert.ok(
      hits.some((hit) => hit.record.path.startsWith("https://create.roblox.com/docs/")),
      "no absolute Roblox doc URL among CFrame hits",
    );
  });

  await checkAsync("query CLI prints roblox results", async () => {
    const { execFile } = await import("node:child_process");
    const { promisify } = await import("node:util");
    const run = promisify(execFile);
    const cli = path.join(HERE, "query.mjs");
    const { stdout } = await run(process.execPath, [cli, "--query", "CFrame", "--source", "roblox", "--limit", "2"], {
      cwd: ROOT_DIR,
    });
    const lines = stdout.split(/\r?\n/).filter((line) => line.startsWith("[roblox]"));
    assert.ok(lines.length >= 2, `expected at least 2 roblox lines, got ${lines.length}`);
  });

  console.log(`integration smoke: ${passed.length}/3 passed`);
}
