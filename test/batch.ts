import { run } from "./harness";

// Many small programs in one build: each becomes a static method of one console class, which calls them in turn and
// writes the number of each that ran to its end. A program that is refused, or that ends the run, leaves the batch,
// and the others are built again without it.

export interface Outcome {
  refused?: string;
  failed?: string;
}

/** Whether a program can be the body of a method: no processing blocks or declarations of a program of its own. */
export function isMethodBody(source: string): boolean {
  return !/^\s*(CLASS|INTERFACE|FORM|REPORT|PROGRAM|FUNCTION|START-OF-SELECTION|END-OF-SELECTION|INITIALIZATION|LOAD-OF-PROGRAM|PARAMETERS?|SELECT-OPTIONS|SELECTION-SCREEN|TABLES|MODULE|DEFINE|INCLUDE|TYPE-POOLS)\b(?!\s*=)/im
    .test(source.replace(/^\*.*$/gm, ""));
}

/** The class of the programs with these numbers, and the number of the program each line belongs to. */
function classOf(sources: string[], numbers: number[]): { source: string; owner: (number | undefined)[] } {
  const lines: string[] = [];
  const owner: (number | undefined)[] = [];
  const add = (text: string, n?: number) => text.split("\n").forEach(line => { lines.push(line); owner.push(n); });
  add("CLASS zcl_probe DEFINITION PUBLIC FINAL CREATE PUBLIC.\n  PUBLIC SECTION.\n    INTERFACES if_oo_adt_classrun.");
  numbers.forEach(n => add(`    CLASS-METHODS p${n}.`, n));
  add("ENDCLASS.\nCLASS zcl_probe IMPLEMENTATION.\n  METHOD if_oo_adt_classrun~main.");
  // each starts with the sy-subrc a program of its own has
  numbers.forEach(n => add(`    sy-subrc = 0.\n    p${n}( ).\n    out->write( \`${n}\` ).`, n));
  add("  ENDMETHOD.");
  for (const n of numbers) {
    add(`  METHOD p${n}.\n${sources[n].trimEnd()}\n  ENDMETHOD.`, n);
  }
  add("ENDCLASS.");
  return { source: lines.join("\n") + "\n", owner };
}

/** Runs the programs, each a method body, and gives the outcome of each; an empty one for a program that ran to its end. */
export function runBatch(sources: string[], files: Record<string, string> = {}): Outcome[] {
  const outcomes: Outcome[] = sources.map(() => ({}));
  let left = sources.map((_, n) => n);
  while (left.length > 0) {
    const { source, owner } = classOf(sources, left);
    const result = run("clas", source, undefined, files);
    if (result.refused !== undefined) {
      const refused = new Set<number>();
      for (const line of result.refused.split("\n")) {
        const n = owner[Number(/:(\d+):\d+: /.exec(line)?.[1] ?? 0) - 1];
        if (n !== undefined) {
          outcomes[n].refused = [outcomes[n].refused, line].filter(t => t !== undefined).join("\n");
          refused.add(n);
        }
      }
      if (refused.size === 0) {
        // the refusal names no line of a program: halve the batch until it names one program
        if (left.length === 1) {
          outcomes[left[0]].refused = result.refused;
          return outcomes;
        }
        for (const half of [left.slice(0, left.length >> 1), left.slice(left.length >> 1)]) {
          runBatch(half.map(n => sources[n]), files).forEach((outcome, k) => { outcomes[half[k]] = outcome; });
        }
        return outcomes;
      }
      left = left.filter(n => !refused.has(n));
      continue;
    }
    const ran = new Set((result.stdout ?? "").split(/\s+/).filter(t => t !== "").map(Number));
    const stopped = left.find(n => !ran.has(n));
    if (stopped === undefined) {
      return outcomes;
    }
    outcomes[stopped].failed = result.failed ?? "";
    left = left.slice(left.indexOf(stopped) + 1);
  }
  return outcomes;
}
