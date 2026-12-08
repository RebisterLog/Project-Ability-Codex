import { execFile } from "node:child_process";
import path from "node:path";
import { promisify } from "node:util";

import { Plugin } from "@opencode/plugin";

import { formatToolError } from "../../tools/rag/lib.mjs";

const run = promisify(execFile);

export default Plugin.define({
  id: "pac.rag",
  async setup(ctx) {
    await ctx.tool.transform((editor) => {
      editor.add({
        name: "rag_search",
        description: "Semantic search across PAC project documentation and Roblox documentation. Returns ranked excerpts with file paths or doc URLs.",
        input: {
          type: "object",
          properties: {
            query: { type: "string", description: "Natural-language question or identifier to search for" },
            source: { type: "string", enum: ["project", "roblox"], description: "Limit results to one corpus" },
            limit: { type: "integer", description: "Number of results (default 5)" },
          },
          required: ["query"],
          additionalProperties: false,
        },
        async execute(input) {
          const args = [path.join(ctx.location.directory, "tools/rag/query.mjs"), "--query", input.query];
          if (input.source) args.push("--source", input.source);
          if (input.limit) args.push("--limit", String(input.limit));
          try {
            const { stdout } = await run("node", args, {
              cwd: ctx.location.directory,
              maxBuffer: 4 * 1024 * 1024,
            });
            return { content: stdout };
          } catch (error) {
            return { content: formatToolError(error) };
          }
        },
      });
    });
  },
});
