import { parentPort } from "node:worker_threads";
import { runCells } from "../harness";

// A worker of test/cells/pool.ts: builds and runs one program of cells per message.
parentPort!.on("message", ({ source, files, work }: { source: string; files: Record<string, string>; work: Record<string, string> }) => {
  try {
    parentPort!.postMessage(runCells(source, files, work));
  } catch (e) {
    parentPort!.postMessage({ error: e instanceof Error ? e.stack ?? e.message : String(e) });
  }
});
