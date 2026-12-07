import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { pipeline } from "@huggingface/transformers";

export const ROOT = path.dirname(path.dirname(path.dirname(fileURLToPath(import.meta.url))));
export const CACHE_DIR = path.join(ROOT, "tools/rag/.cache");
export const MODEL_DIR = path.join(CACHE_DIR, "models");

const MODEL_ID = "Xenova/multilingual-e5-small";
const CHUNK_SIZE = 1000;
const OVERLAP = 150;
const DIM = 384;

let embedderPromise;

function splitContent(text) {
  const pieces = [];
  let buffer = "";
  let rest = text;
  while (rest.length > CHUNK_SIZE) {
    if (buffer) {
      pieces.push(buffer);
      buffer = "";
    }
    pieces.push(rest.slice(0, CHUNK_SIZE));
    rest = rest.slice(CHUNK_SIZE - OVERLAP);
  }
  for (const line of rest.split(/\r?\n/)) {
    const candidate = buffer ? `${buffer}\n${line}` : line;
    if (candidate.length > CHUNK_SIZE) {
      if (buffer) pieces.push(buffer);
      buffer = line;
    } else {
      buffer = candidate;
    }
  }
  if (buffer) pieces.push(buffer);
  return pieces;
}

export function chunkDocuments(documents) {
  const chunks = [];
  for (const document of documents) {
    const sections = [];
    let heading = "";
    let body = "";
    const flush = () => {
      if (body.trim()) sections.push({ heading, body: body.trim() });
      body = "";
    };
    for (const line of document.text.split(/\r?\n/)) {
      const match = /^(#{1,6})\s+(.+)$/.exec(line);
      if (match) {
        flush();
        heading = match[2].trim();
      } else {
        body += `${line}\n`;
      }
    }
    flush();
    for (const section of sections) {
      const prefix = `[${document.title}] ${document.path}${section.heading ? ` ${section.heading}` : ""} `;
      for (const [index, piece] of splitContent(section.body).entries()) {
        chunks.push({
          id: `${document.source}:${document.path}:${section.heading}:${index}`,
          source: document.source,
          path: document.path,
          title: document.title,
          heading: section.heading,
          text: `${prefix}${piece}`,
        });
      }
    }
  }
  return chunks;
}

export async function loadEmbedder() {
  if (!embedderPromise) {
    embedderPromise = pipeline("feature-extraction", MODEL_ID, {
      dtype: "q8",
      cache_dir: MODEL_DIR,
    });
  }
  return embedderPromise;
}

export async function embedPassages(embedder, texts) {
  if (texts.length === 0) return new Float32Array(0);
  const output = await embedder(texts.map((text) => `passage: ${text}`), {
    pooling: "mean",
    normalize: true,
  });
  return Float32Array.from(output.data);
}

export async function embedQuery(embedder, query) {
  const output = await embedder(`query: ${query}`, { pooling: "mean", normalize: true });
  return Float32Array.from(output.data);
}

export function writeIndex(index, dir = CACHE_DIR) {
  mkdirSync(dir, { recursive: true });
  const { vectors, ...metadata } = index;
  writeFileSync(path.join(dir, "index.json"), JSON.stringify(metadata, null, 2));
  writeFileSync(path.join(dir, "vectors.bin"), Buffer.from(vectors.buffer, vectors.byteOffset, vectors.byteLength));
}

export function readIndex(dir = CACHE_DIR) {
  const metadata = JSON.parse(readFileSync(path.join(dir, "index.json"), "utf8"));
  const buffer = readFileSync(path.join(dir, "vectors.bin"));
  const vectors = new Float32Array(buffer.buffer, buffer.byteOffset, buffer.byteLength / 4);
  return { ...metadata, vectors };
}

export function formatToolError(error) {
  const detail = [error.stdout, error.stderr].filter(Boolean).join("") || error.message;
  return `rag_search failed: ${detail}`;
}

export function search(index, queryVector, { source, limit = 5 } = {}) {
  const queryNorm = Math.sqrt(queryVector.reduce((sum, value) => sum + value ** 2, 0));
  const hits = [];
  for (const [index0, record] of index.records.entries()) {
    if (source && record.source !== source) continue;
    const start = index0 * DIM;
    let dot = 0;
    let norm = 0;
    for (let i = 0; i < DIM; i += 1) {
      dot += queryVector[i] * index.vectors[start + i];
      norm += index.vectors[start + i] ** 2;
    }
    const score = norm === 0 ? 0 : dot / (Math.sqrt(norm) * queryNorm);
    hits.push({ score, record });
  }
  hits.sort((a, b) => b.score - a.score);
  return hits.slice(0, limit);
}
