import * as os from "node:os";
import * as path from "node:path";
import { Worker } from "node:worker_threads";
import { tmp, type CellsRun } from "../harness";
import { gateMemory } from "./start_gate";

/**
 * How many programs of cells are built and run at once, each in a worker thread of its own (test/cells/worker.ts):
 * CELLS_JOBS, else 32 on a machine of 64 cores or more and 8 at most on any other. A build takes about a gigabyte and
 * every core go build gets, so more is not always faster; on a machine that is unstable under load, set it lower. The
 * workers start their processes one at a time (test/cells/start_gate.ts).
 */
const CORES = os.availableParallelism();
export const JOBS = Number(process.env.CELLS_JOBS) || (CORES >= 64 ? 32 : Math.min(8, Math.max(1, CORES - 1)));

interface Job {
  source: string;
  files: Record<string, string>;
  work: Record<string, string>;
  user?: string;
  resolve(run: CellsRun): void;
  reject(error: Error): void;
}

/** Workers that build and run programs of cells, first come first served. */
class Pool {
  private readonly queue: Job[] = [];
  private readonly idle: Worker[] = [];
  private readonly busy = new Map<Worker, Job>();
  private workers = 0;
  private readonly gate = gateMemory();

  /**
   * Builds and runs a program of cells: files are more files of its package, work those of its working folder, user
   * the user of the setup file of the cells it runs as.
   */
  run(source: string, files: Record<string, string>, work: Record<string, string> = {}, user?: string): Promise<CellsRun> {
    return new Promise((resolve, reject) => {
      this.queue.push({ source, files, work, user, resolve, reject });
      this.next();
    });
  }

  private next(): void {
    while (this.queue.length > 0) {
      const worker = this.idle.pop() ?? (this.workers < JOBS ? this.spawn() : undefined);
      if (worker === undefined) {
        return;
      }
      const job = this.queue.shift()!;
      this.busy.set(worker, job);
      // an idle worker does not keep the process alive, a busy one does
      worker.ref();
      worker.postMessage({ source: job.source, files: job.files, work: job.work, user: job.user });
    }
  }

  private spawn(): Worker {
    this.workers++;
    const worker = new Worker(path.join(__dirname, "worker.js"), { workerData: { tmp, gate: this.gate } });
    worker.on("message", (message: CellsRun | { error: string }) => {
      const job = this.busy.get(worker)!;
      this.busy.delete(worker);
      worker.unref();
      this.idle.push(worker);
      if ("error" in message) {
        job.reject(new Error(message.error));
      } else {
        job.resolve(message);
      }
      this.next();
    });
    worker.on("error", error => {
      const job = this.busy.get(worker);
      this.busy.delete(worker);
      this.workers--;
      job?.reject(error);
      this.next();
    });
    return worker;
  }
}

export const pool = new Pool();
