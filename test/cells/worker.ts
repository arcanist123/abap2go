import { parentPort, workerData } from "node:worker_threads";
import { runCells } from "../harness";
import { installGate } from "./start_gate";

// A worker of test/cells/pool.ts: builds and runs one program of cells per message, its processes started through the
// gate of test/cells/start_gate.ts.
installGate((workerData as { gate: SharedArrayBuffer }).gate);
parentPort!.on("message", ({ source, files, work, user }:
    { source: string; files: Record<string, string>; work: Record<string, string>; user?: string }) => {
  try {
    parentPort!.postMessage(runCells(source, files, work, user));
  } catch (e) {
    parentPort!.postMessage({ error: e instanceof Error ? e.stack ?? e.message : String(e) });
  }
});
