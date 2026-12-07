# RAG documentation search

Agents can search project documentation and Roblox documentation with one ranked, semantic query through the `rag_search` tool.

## Usage

- `rag_search({ query, source?, limit? })` — `source` is `project` (Obsidian notes, `AGENTS.md`, `README.md`) or `roblox` (Roblox Creator Documentation). Omit `source` to search both corpora together; `limit` defaults to 5.
- Results are ranked excerpts with a file path or an absolute Roblox docs URL, so they can be opened and verified.
- On a fresh clone, run `npm install` first, then `npm run rag:index` once; the first build downloads the embedding model and the Roblox snapshot.
- The local snapshot is cached for 7 days. Rebuild it after changing project docs or when the Roblox snapshot is stale: `npm run rag:index`.
- Checks: `npm run rag:smoke` verifies indexing and retrieval.

## Notes

- The index and the local embedding model live in `tools/rag/.cache/` and are gitignored. Query-time work is offline.
- Roblox docs are fetched from `https://create.roblox.com/docs/llms-full.txt`; this is a snapshot, not a live lookup. Use the Roblox Studio docs tools for live API questions.
