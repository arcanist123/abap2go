import type * as ChildProcess from "node:child_process";

// The gate the workers of test/cells/pool.ts start their processes through: one start at a time, each at least
// START_GAP milliseconds after the one before, whichever worker makes it. Many workers starting processes at the same
// moment make Windows fail to start some of them (exit code 0xC0000142); the processes still run side by side.

/** The milliseconds between two starts: CELLS_START_GAP, else 20. */
export const START_GAP = Number(process.env.CELLS_START_GAP) || 20;

/** The memory the gate keeps in, shared by the workers: a lock, and the time of the last start. */
export function gateMemory(): SharedArrayBuffer {
  return new SharedArrayBuffer(16);
}

/**
 * Makes every execFileSync and spawnSync of this thread pass the gate before its process starts. The modules call
 * them through the module object of node:child_process, so the code that builds and runs a program needs no change.
 */
export function installGate(memory: SharedArrayBuffer): void {
  const lock = new Int32Array(memory, 0, 1);
  const last = new Float64Array(memory, 8, 1);
  const pause = new Int32Array(new SharedArrayBuffer(4));
  const pass = () => {
    while (Atomics.compareExchange(lock, 0, 0, 1) !== 0) {
      Atomics.wait(lock, 0, 1);
    }
    try {
      const wait = last[0] + START_GAP - Date.now();
      if (wait > 0) {
        Atomics.wait(pause, 0, 0, wait);
      }
      last[0] = Date.now();
    } finally {
      Atomics.store(lock, 0, 0);
      Atomics.notify(lock, 0, 1);
    }
  };
  // the module object itself: an import would give a copy of it
  // eslint-disable-next-line @typescript-eslint/no-require-imports
  const module = require("node:child_process") as typeof ChildProcess;
  const execFileSync = module.execFileSync;
  const spawnSync = module.spawnSync;
  module.execFileSync = ((...args: Parameters<typeof execFileSync>) => {
    pass();
    return execFileSync(...args);
  }) as typeof execFileSync;
  module.spawnSync = ((...args: Parameters<typeof spawnSync>) => {
    pass();
    return spawnSync(...args);
  }) as typeof spawnSync;
}
