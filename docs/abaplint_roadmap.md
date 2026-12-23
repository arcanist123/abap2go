# abaplint roadmap

The work abap2go does in [abaplint](https://github.com/abaplint/abaplint) (parser, check_syntax): a line of work of
its own, next to the compiler's in [compiler_roadmap.md](compiler_roadmap.md). This file holds the rules and the
plan: what to pick up next, in order, and why. The status of issues and PRs is kept in the tracking issue
[#4878](https://github.com/abaplint/abaplint/issues/4878) (2026-11-29): when an issue or PR opens, closes or is
merged, the tracking issue is edited, not this file. A bare issue or PR number (`#N`) belongs to abaplint/abaplint and links
there; issues and PRs on the fork are written `arcanist123/abaplint#N`. Open issues and PRs are listed by
`gh issue list -R arcanist123/abaplint`, `gh issue list -R abaplint/abaplint --author @me` and
`gh pr list -R abaplint/abaplint --author @me`; this file records their priority and what they mean for abap2go, not a
copy of their state. The status entries below are as they stood on 2026-11-29.

## Rules

- **Gaps in abaplint are raised as issues on the fork and not fixed from here** (2026-12-17). This replaces what the rules
  below say about fixing valid code within the milestone, in the patch and with a PR; they still decide what is raised and
  in which order it matters. A test case that such a gap affects is not run, with the issue named as the reason
- ABAP behaviour is the reference, not abaplint's rules. **Classic modern ABAP is the reference**: the current
  on-premise language with its modern syntax (7.40 and later), not ABAP Cloud. The target release is abaplint's `v816`
  (2026-12-22, `v758` before): a fix has to work with that version
- the expected behaviour is worked out (keyword documentation) and written down as tests before it goes into code
  or a PR. Before raising an issue, tell a syntax error from a warning: ABAP accepts code with warnings, so a case
  that is expected to give only a warning is valid code, and abaplint is right to accept it
- **only the parser and check_syntax count**, including syntax errors that abaplint reports through a rule (see
  "Rules that replace the syntax check"). Style rules, rule options, rule false positives and rule ideas are not
  picked up, however small. Before taking an issue, ask: does it change what abaplint does with valid or invalid
  ABAP? If not, skip it
- also out of scope: releases below 7.40, refactoring, feature requests, and issues that need the reporter's
  private dependencies
- of the list processor's statements only `WRITE` is in scope, as in the compiler
  ([compiler_roadmap.md](compiler_roadmap.md), "Purpose"): issues about `ULINE`, `SKIP`, `NEW-LINE`, `FORMAT`,
  `TOP-OF-PAGE` and the others are not picked up or raised. Of `WRITE`, only strings are (2026-11-27): issues about its
  positions and lengths, its formatting additions, `WRITE … TO` and the output lengths of dictionary types are not
  picked up or raised either
- **only valid ABAP that abaplint does not parse correctly is fixed, and only where it affects the current milestone**
  (2026-12-08, replacing the rule "until the compiler reaches milestone 1" of 2026-11-28; the milestone is in
  [compiler_roadmap.md](compiler_roadmap.md)). Parsed correctly means: abaplint parses the code, accepts it, builds
  the concrete syntax tree as ABAP reads it and gives it the right types; the compiler takes its types and its tree
  from abaplint, so a wrong one becomes wrong native code. A case that no program of the milestone can run into is
  out of scope: it may be recorded as an issue on the fork, but gets no test, fix or PR. What the compiler runs into
  within the milestone is fixed right away, before the other work. The other rules here apply within that scope
- **the input is assumed to be valid ABAP** ("Valid input is assumed" in [aot_for_abap.md](aot_for_abap.md)):
  invalid code is undefined, whatever abaplint does with it. Invalid code that abaplint accepts, or parses into a
  wrong tree, is not fixed here, and abap2go implements no syntax validation of its own: no new check in layer 2,
  the compiler or anywhere else (see "Two layers"). Every case of invalid ABAP that abaplint accepts, in or out of
  the milestone, is recorded as an issue on the fork (see "Where issues go"), grouped so that there are no more
  issues than needed

## Two layers

**Since 2026-11-29 invalid code that abaplint accepts is undefined** ("Valid input is assumed" in
[aot_for_abap.md](aot_for_abap.md)): it gets no abaplint PR and no new layer 2 check, and the waiting PRs that only add
checks are no longer ported. The layer 2 checks that exist stay while they cost nothing; since 2026-12-08 no syntax
validation is implemented anywhere in abap2go, the compiler included. Layer 1 work is unchanged: valid code that
abaplint fails to parse, rejects or mistypes is fixed here. What follows describes the two layers as
they stand.

Decided 2026-11-27.

**Layer 1: abaplint, as released.** Its parser, check_syntax and types are taken as they are, from the pinned
release and the patch. What it reports is accepted as reported. Raised and fixed here, and sent upstream:
- valid ABAP that does not parse
- valid ABAP that check_syntax rejects
- valid ABAP that is typed wrongly: a wrong built-in type, a lost length or size, `VoidType` where a type is known,
  or no types and references at all, where the syntax check skips a statement
- a concrete syntax tree of valid code built wrongly: a statement or expression parsed as the wrong node, or with
  its parts in the wrong place. The compiler reads the tree, so it has to describe the code as ABAP reads it. A
  wrong tree of invalid code is not fixed (2026-12-08)

A type fix is kept as small as it can be and
comes with what keeps valid code valid; it does not add checks of its own. The patch holds such fixes only until a
release has them. Layer 1 must be right first: on the first error in a block, check_syntax stops typing the rest of
that block, so where abaplint rejects valid code, layer 2 does not see the code after it.

**Layer 2: abap2go's own checks**, in `src/check/` (see [compiler_roadmap.md](compiler_roadmap.md)). They run after
abaplint's checks, on its syntax tree, scopes and types, through its public API only, and report in its `Issue`
format. They cover:
- invalid ABAP that abaplint accepts
- the rules of Unicode programs that abaplint does not apply: abaplint does not read the Unicode flag (`UCCHECK`).
  A program without the flag is refused by the scope pass, not by layer 2 (see
  [aot_for_abap.md](aot_for_abap.md), "Four kinds of refusal")
- the value ranges, overflow and sizes of the internal types `b` and `s` (`INT1`, `INT2`), once layer 1 gives the
  size (see [#4631](https://github.com/abaplint/abaplint/pull/4631))
- the absolute position of code expanded from a macro: abaplint lexes an expanded macro as new text, so its tokens
  only carry the position of the call

### Valid code that abaplint rejects

This cannot be handled in layer 2. abap2go does not ignore or filter out an abaplint finding: check_syntax stops
typing the block at its first error, so the code after it has no types, and the compiler would build from a
partial picture. Where such a case affects milestone 1 (see "Rules"), it is therefore always fixed in layer 1, and
comes before every other layer 1 fix:
1. the case goes into abap2go's tests at once, with the abaplint issue linked, expecting the build to refuse it
   with abaplint's finding as long as abaplint gives one
2. the fix goes into the patch the day it is written, and the same fix goes upstream as a PR branched from `main`.
   The test then expects the code to build
3. a fix that needs the code of another open PR is the one case where a waiting PR on the fork is still opened, so
   that the patch has it at once (see "Two kinds of PRs")
4. if the maintainer prefers another approach, the fix follows his review. If he declines it, or a fix is too large
   to offer upstream, abap2go carries it in the patch for good, as a waiting PR on the fork with base `main` (see
   "When upstream changes or rejects a PR"), and pays the cost of rebasing it when the pin moves
5. code that only a non-Unicode program allows is not fixed in layer 1: abap2go refuses non-Unicode programs as a
   whole (see layer 2), so abaplint rejecting such code needs no fix

The same holds for valid code that abaplint types wrongly: the compiler takes its types, so the fix is in layer 1,
in the patch at once, and never a correction inside the compiler.

### Layer 2 checks

A layer 2 check is written, tested and changed at abap2go's pace, without an abaplint PR, and needs no issue; an
issue on the fork records a case that no check covers yet. When an abaplint release reports the same case in every
form, our check goes, and its test then expects abaplint's finding. A layer 2 check can still be offered upstream
later, as a single PR, where it may also help abaplint's users.

### Moving over

What is open in this file from before the decision is moved over as follows:
- open upstream PRs stay as they are; the maintainer merges or declines them at his pace
- upstream PRs and waiting PRs that only add checks for invalid code are ported to layer 2, and leave the patch as
  each port lands. Waiting PRs on the fork are then closed, so the chains end
- upstream PRs that mix a type fix and new checks are split: the type fix stays, the checks move to layer 2 (#4832,
  the first such PR, was released whole in 2.120.123 before it was split)
- issues about invalid ABAP that abaplint accepts, upstream and on the fork, stay open and are linked from the layer
  2 check that covers them

## How a fix gets in

### Principle

This section is about layer 1 fixes (see "Two layers"). A fix goes into abap2go the day it is written, through the
patch, whether upstream has taken it or not. Upstream gets the same fixes as small PRs, one issue (or a few close
ones) each, at the maintainer's pace. Upstream's own improvements reach abap2go with a newer release, when the pin
moves. A layer 1 fix rarely needs another open PR; where one does, it is a waiting PR on the fork as below, so that
the patch has it at once. Checks for invalid code are no longer waiting PRs: they go to layer 2.

### The package

Since 2026-12-22 there is no patch on an abaplint release any more. `package.json` names a build of the branch `abap2go` of
the fork: upstream `main` plus one commit per fix that upstream does not have yet. `scripts/abaplint-package.sh` compiles the
pushed branch, attaches the package to a release of the fork, tagged `abap2go-<commit>`, and installs it from there; it runs
no tests. While working on a fix, `scripts/abaplint-local.sh` compiles a local abaplint checkout into `node_modules` in
seconds, and `scripts/abaplint-local.sh --restore` undoes that. `npm test` does the same first if there is a checkout in
`../abaplint-abap2go`, unless `ABAPLINT=pinned` is set; CI takes the package. A fix that upstream merges drops out when the branch is
rebased onto upstream `main`. Where this file says that a fix is in the patch, read: on that branch.

### Two kinds of PRs

**Upstream PRs** (`abaplint/abaplint`) are what the maintainer reviews and merges. Each one is branched from upstream
`main` and contains only its own commits. No stacked PRs: the maintainer does not take a PR whose branch builds on
another open one, and sets it to draft (#4761). An upstream PR is not moved to the fork, whatever its state, unless
the open pull request limit needs its slot (see "Working with upstream").

**Waiting PRs** (`arcanist123/abaplint`) hold fixes that cannot go upstream yet because they need the code of an open
upstream PR: the same file, its helpers, or its tests. A waiting PR

- has a branch of its own as head, and as base the branch it builds on (the upstream PR's branch, or the head of
  another waiting PR), so its diff shows only its own change. A base of `main` would show the whole stack
- is **never merged on the fork**: the fork's `main` mirrors upstream. The PR only keeps the change, its diff, its
  review and its turn; it is closed when its upstream PR is opened
- says in its body that it is a waiting PR, what it builds on and which issues it fixes, worded as for upstream
- is linked in the tracking issue next to the issue it fixes

Waiting PRs merge cleanly into the patch after the upstream PRs, as each one contains the branch it builds on.

### Steps for a fix

1. Work out the expected behaviour, and raise an issue on the fork (see "Where issues go").
2. Is the code it needs on upstream `main` already, with no open PR changing the same code?
   - yes: branch from upstream `main`
   - no: branch from the branch of the open PR it builds on (the last one in the queue for that code)
3. Write the fix and its tests, run abaplint's tests (see "Testing in abaplint"), push the branch to the fork.
4. Open the PR:
   - branched from `main`: upstream, with the snippets and the expected behaviour in its body, and `closes #N` for
     the upstream issues it fixes. It does not link fork issues
   - branched from another PR's branch: a waiting PR on the fork with that branch as base
5. Add the PR to the tracking issue.
6. Put the fix on the branch `abap2go` as one commit, push it, run `scripts/abaplint-package.sh`, and commit
   `package.json` and `package-lock.json`.

### When a waiting PR goes up

Once the PR it builds on is merged upstream:

1. Rebase its branch onto upstream `main` so that only its own commits are left
   (`git rebase --onto upstream/main <old base> <branch>`), run abaplint's tests again, force-push to the fork.
2. Open the upstream PR from that branch, as in step 4 above.
3. Close the waiting PR with a link to the upstream one.
4. The waiting PRs on top of it keep the same base branch name, so GitHub shows them against the rebased branch;
   rebase each one too when its diff shows more than its own change.
5. Update the tracking issue, and regenerate the patch.

One waiting PR goes up at a time per chain, in the order listed; independent chains go up independently.

### Where issues go

All new issues are raised on the fork, `arcanist123/abaplint` (2026-11-27), for valid code that abaplint mistreats
as for invalid code that it accepts. Upstream gets PRs only (2026-11-28), apart from the
exceptions below. In the upstream tracker the issues by the
author already outnumber everyone else's, and a fix arrives upstream as a PR that explains itself, so an upstream
issue next to it only adds to the maintainer's queue. The fork's issues are the backlog: public, worded by the same
rules as upstream text, and closed by us when the fix is merged upstream, or as not needed.

- the author's issues raised upstream before that were moved to the fork on 2026-11-29 and closed upstream as not
  planned; their entries here carry the fork numbers
- upstream keeps the questions that wait for the maintainer's answer
  ([#4690](https://github.com/abaplint/abaplint/issues/4690),
  [#4753](https://github.com/abaplint/abaplint/issues/4753)) and the tracking issue
  [#4878](https://github.com/abaplint/abaplint/issues/4878), which lists the open fork issues by layer with their open
  PRs and is edited when fork issues or PRs open or close. PRs close upstream issues with `closes #N`
- a case that an open issue already describes, upstream or on the fork, is not raised again
- this may change if the maintainer says he would rather have the issues upstream

### When upstream changes or rejects a PR

- **changes asked in review**: they go onto the PR's branch, and regenerating the patch takes its new head. Waiting
  PRs on top of it are rebased onto the new head, and fixed if the change touches them
- **rejected** (closed without a merge): the patch would lose it, so it is opened again as a waiting PR on the fork
  with base `main`, and stays part of abap2go's abaplint. The waiting PRs on top of it keep their base
- **fixed upstream another way**: the conflict shows when abap2go moves to a newer release, and our version is closed
  then

### Taking what is new upstream

Rebase the branch `abap2go` onto upstream `main`, run abaplint's tests, push it, then run `scripts/abaplint-package.sh`.

### Working with upstream

The maintainer (larshp) reviews and merges. Do not merge `main` into an open PR or press
"Update branch" unless GitHub shows a conflict or the maintainer asks: an out-of-date branch is fine, and an update
restarts CI and races with his merges. A PR may close other people's issues through `closes #N`, but other people's
issues are never closed by hand: for one that is already fixed, comment with the evidence (PR, test) and let the
reporter or the maintainer close it. Our own issues we close ourselves, also when one turns out to be raised in
error.

**Five open pull requests at most** per author in abaplint/abaplint (2026-11-29). Above it `gh pr create` fails with
"does not have the correct permissions to execute `CreatePullRequest`". The slots go to layer 1 fixes, valid code that
abaplint rejects or types wrongly; PRs that only add checks wait. A fix with no slot keeps its branch on the fork and
goes up when a PR is merged or closed. To make room, #4761, #4684, #4635 and #4633 were closed on 2026-11-29, with a
comment and their branches kept on the fork. All others are merged since 2026-11-29: no PR is open, and all five slots
are free.

### Testing in abaplint

`npm test`/`--parallel` gives 25-37 "statement type" failures, all 250ms timeouts under load,
and a timeout skips the rest of that file. Serial:
`npx mocha --no-config --no-package --recursive build/test/abap/syntax` (the package.json `spec` overrides a folder
argument otherwise).

## Now: what abap2go has run into

Reviewed 2026-11-26 against abaplint `main` `fc504b57`: every open issue in this file still behaves on `main` as it
describes. PRs and fork issues reviewed again on 2026-11-27.

**Next (proposed 2026-12-17).** The snippets of every open fork issue were run through abaplint again, `main` at
2.120.147 with [PR #5161](https://github.com/abaplint/abaplint/pull/5161) on top. Valid code that abaplint mistreats, in this order:

1. [x] In the milestone: [arcanist123/abaplint#140](https://github.com/arcanist123/abaplint/issues/140) `FOR … IN itab` with a dynamic
   key, `USING KEY (name)`, and with `FROM`, `TO` or `STEP` in front of `USING KEY` or `INDEX INTO`, does not parse; released in 2.120.151, the test case runs (2026-12-21)
2. [ ] In the milestone: [arcanist123/abaplint#150](https://github.com/arcanist123/abaplint/issues/150) `COMPUTE x = y = 3.` does not parse
3. [x] In the milestone, found with `COND`, `SWITCH` and `LET` on 2026-12-17; 27 test cases waited for them.
   All released by 2.120.151 (2026-12-21): all 27 test cases run and pass (the 2 with `LET` in a branch of `COND` and the 3 with
   `EXACT` and `LET` since the compiler compiles them, 2026-12-21):
   - [arcanist123/abaplint#151](https://github.com/arcanist123/abaplint/issues/151) `LET` behind `THEN` and `ELSE` does not parse (8 test cases)
   - [arcanist123/abaplint#152](https://github.com/arcanist123/abaplint/issues/152) `EXACT` with `LET` does not parse (3)
   - [arcanist123/abaplint#153](https://github.com/arcanist123/abaplint/issues/153) `LET` with the name of an earlier helper field and a text literal of another length is rejected (4)
   - [arcanist123/abaplint#154](https://github.com/arcanist123/abaplint/issues/154) `#` of `COND` in `LOOP AT` and `APPEND LINES OF` gets the type of a row (3) instead of the type of the first result
   - [arcanist123/abaplint#157](https://github.com/arcanist123/abaplint/issues/157) `#` of `COND` in a string template, as the first operand of a calculation and as the operand of `SWITCH` gets a type from
     outside instead of the type of the first result (6)
   - [arcanist123/abaplint#155](https://github.com/arcanist123/abaplint/issues/155) `#` in the index of a table expression, `t[ COND #( … ) ]` and `t[ CONV #( … ) ]`, gets the row type instead of `i` (2)
   - [arcanist123/abaplint#156](https://github.com/arcanist123/abaplint/issues/156) a constructor expression behind a leading sign, `- COND i( … )` and `- CONV i( … )`, is not checked (1)
4. [x] In the milestone, found with `FOR` and `REDUCE` on 2026-12-17; 25 test cases waited for an issue, 21 of them
   for these. All released by 2.120.151 (2026-12-21): 19 of the 25 test cases pass, and the other 6 since the compiler compiles
   `FOR GROUPS … IN GROUP` (2026-12-21):
   - [arcanist123/abaplint#162](https://github.com/arcanist123/abaplint/issues/162) `FOR <fs> IN itab INDEX INTO i` is rejected (4 test cases)
   - [arcanist123/abaplint#163](https://github.com/arcanist123/abaplint/issues/163) `INIT <fs> TYPE type` does not parse (6)
   - [arcanist123/abaplint#164](https://github.com/arcanist123/abaplint/issues/164) `FOR GROUPS … IN GROUP g` does not parse (6)
   - [arcanist123/abaplint#165](https://github.com/arcanist123/abaplint/issues/165) a variable declared with `INIT x TYPE type` gets the type of the `REDUCE` (5)
5. [x] In the milestone, found with `CORRESPONDING` on 2026-12-17: [arcanist123/abaplint#169](https://github.com/arcanist123/abaplint/issues/169)
   `DISCARDING DUPLICATES` in a mapping does not parse; 9 test cases waited for it. Released by 2.120.151, the 9
   pass (2026-12-21)
6. [x] In the milestone, found with `FILTER` on 2026-12-17: [arcanist123/abaplint#170](https://github.com/arcanist123/abaplint/issues/170)
   `EXCEPT` behind `USING KEY` does not parse; 38 test cases waited for it, and 1 with `APPEND LINES OF` for
   [arcanist123/abaplint#154](https://github.com/arcanist123/abaplint/issues/154). Released by 2.120.151, the 39 pass (2026-12-21)
7. [x] In the milestone, found with the table forms of the string statements on 2026-12-18:
   [arcanist123/abaplint#175](https://github.com/arcanist123/abaplint/issues/175) the inline table of `SPLIT … INTO TABLE`
   gets no table kind and no primary key; 5 test cases waited for it. Released by 2.120.151, the 5 pass
   (2026-12-21)
8. [x] In the milestone: [arcanist123/abaplint#149](https://github.com/arcanist123/abaplint/issues/149) `t = w = VALUE #( … )`: `#` gets the type of the first
   target instead of the last; released by 2.120.151, the test case passes (2026-12-21)
9. [x] In the milestone, found with the result additions `ASSIGNING` and `REFERENCE INTO` of the table statements on
   2026-12-20 and 2026-12-21; 25 test cases waited for them. All released by 2.120.151: the 23 they still
   held back pass (2026-12-21):
   - [arcanist123/abaplint#182](https://github.com/arcanist123/abaplint/issues/182) `ASSIGNING` and `REFERENCE INTO` in front of
     `INDEX` in `MODIFY` do not parse
   - [arcanist123/abaplint#183](https://github.com/arcanist123/abaplint/issues/183) `FIELD-SYMBOL( )` behind `ASSIGNING` of
     `MODIFY` gets no type and of `INSERT` the type of the work area (12 test cases with #182)
   - [arcanist123/abaplint#186](https://github.com/arcanist123/abaplint/issues/186) `SORTED BY` in front of `ASSIGNING` and
     `REFERENCE INTO` in `APPEND` does not parse, and behind them is accepted (6)
   - [arcanist123/abaplint#187](https://github.com/arcanist123/abaplint/issues/187) `FIELD-SYMBOL( )` behind `ASSIGNING` of
     `COLLECT` gets no type (7), and `ASSIGNING … CASTING` of `COLLECT` does not parse
10. [ ] In the milestone, found with `LOOP AT … TO idx` of another type than `i` on 2026-12-21:
   [arcanist123/abaplint#188](https://github.com/arcanist123/abaplint/issues/188) `FROM`, `TO` and `STEP` of a type other
   than an integer type are accepted together with `STEP`, which is expected to be a syntax error; abap2go compiles such
   a loop, converting them as without `STEP`. No test case waits for it
11. [x] In the milestone, found with field symbols and references to a group on 2026-12-21:
   [arcanist123/abaplint#192](https://github.com/arcanist123/abaplint/issues/192) a group of the included type of
   `INCLUDE TYPE … AS name RENAMING WITH SUFFIX` becomes an ordinary component, which the dump would give storage of its
   own; 4 test cases waited for it. [PR #5240](https://github.com/abaplint/abaplint/pull/5240), in the
   patch on 2.120.151 (2026-12-21): 1 passes, and 3, a field symbol or a reference to such a group, wait for the compiler
   as those to a plain group do
12. [ ] `NEW`, started although the compiler does not need it yet:
   [arcanist123/abaplint#78](https://github.com/arcanist123/abaplint/issues/78) (`LET`, `FOR`, `BASE`, `LINES OF`,
   default components) is merged as [PR #5161](https://github.com/abaplint/abaplint/pull/5161), not released yet;
   [arcanist123/abaplint#146](https://github.com/arcanist123/abaplint/issues/146) (`LET … IN` without parameters) builds on it
   and can go up now
13. [ ] In the milestone, found with structures as key components on 2026-12-21: [arcanist123/abaplint#212](https://github.com/arcanist123/abaplint/issues/212)
    `FILTER … WHERE s-a = …` with `s` a structured component of the key is refused; 1 test case waits for it
14. [x] In the milestone, found in the second inventory of its refusals on 2026-12-22: [arcanist123/abaplint#243](https://github.com/arcanist123/abaplint/issues/243)
    `READ TABLE itab result [USING KEY key] WHERE log_exp` did not parse, in any result form: on the branch
    `abap2go` since 2026-12-22 ([arcanist123/abaplint#263](https://github.com/arcanist123/abaplint/pull/263)), and its 122
    test cases pass
15. [ ] In the milestone, found with the lookup form of `CORRESPONDING` on 2026-12-22, neither parses:
    [arcanist123/abaplint#256](https://github.com/arcanist123/abaplint/issues/256) a component of a structure on the left side of
    `USING` (`USING s-a = k`), 6 test cases, and [arcanist123/abaplint#257](https://github.com/arcanist123/abaplint/issues/257)
    `itab DISCARDING DUPLICATES FROM lookup_tab`, 1 test case

Not in the milestone, so each waits for the compiler step that needs it (see "Later" and "Parked"):
- [arcanist123/abaplint#124](https://github.com/arcanist123/abaplint/issues/124) `DELETE itab.` outside a `LOOP` is reported as
  "Table does not have header line": the short forms of `DELETE` and `MODIFY`
- [arcanist123/abaplint#26](https://github.com/arcanist123/abaplint/issues/26) the valid part: a constant of type `f` with the
  value 0 as offset of a numeric field, `i+lc_f0`, is reported. Constants of the other types in the issue are invalid
  code that is accepted
- [arcanist123/abaplint#68](https://github.com/arcanist123/abaplint/issues/68) `NEW lcl( )->attr = 1.`: objects
- [arcanist123/abaplint#46](https://github.com/arcanist123/abaplint/issues/46) `ALPHA` on a field symbol typed `data`; `simple`
  and `csequence` are accepted now: generic field symbols
- [arcanist123/abaplint#54](https://github.com/arcanist123/abaplint/issues/54) and
  [arcanist123/abaplint#55](https://github.com/arcanist123/abaplint/issues/55) dataset statements: file access
- [arcanist123/abaplint#69](https://github.com/arcanist123/abaplint/issues/69) `INSERT itab.`: tables with a header line

Nothing is left to fix for these fork issues, so they can be closed: [#17](https://github.com/arcanist123/abaplint/issues/17), [#24](https://github.com/arcanist123/abaplint/issues/24), [#48](https://github.com/arcanist123/abaplint/issues/48), [#51](https://github.com/arcanist123/abaplint/issues/51), [#52](https://github.com/arcanist123/abaplint/issues/52), [#59](https://github.com/arcanist123/abaplint/issues/59), [#62](https://github.com/arcanist123/abaplint/issues/62),
[#63](https://github.com/arcanist123/abaplint/issues/63), [#64](https://github.com/arcanist123/abaplint/issues/64), [#65](https://github.com/arcanist123/abaplint/issues/65), [#70](https://github.com/arcanist123/abaplint/issues/70), [#71](https://github.com/arcanist123/abaplint/issues/71),
[#82](https://github.com/arcanist123/abaplint/issues/82), [#83](https://github.com/arcanist123/abaplint/issues/83), [#93](https://github.com/arcanist123/abaplint/issues/93), [#97](https://github.com/arcanist123/abaplint/issues/97), [#99](https://github.com/arcanist123/abaplint/issues/99), [#100](https://github.com/arcanist123/abaplint/issues/100),
[#101](https://github.com/arcanist123/abaplint/issues/101), [#107](https://github.com/arcanist123/abaplint/issues/107), [#135](https://github.com/arcanist123/abaplint/issues/135), [#136](https://github.com/arcanist123/abaplint/issues/136), [#139](https://github.com/arcanist123/abaplint/issues/139), [#141](https://github.com/arcanist123/abaplint/issues/141). Of #24, a constant of
type `f` is left to #26; of #101, the obsolete dictionary types stay unknown.

**Invalid code that abaplint still accepts (2026-12-17)**, recorded and not scheduled (see "Rules"). Grouped by what
one change could cover, in case it is picked up:
- `NEW`, on top of PR #5161: [#147](https://github.com/arcanist123/abaplint/issues/147) (component given twice), [#148](https://github.com/arcanist123/abaplint/issues/148) (type of a single row), [#74](https://github.com/arcanist123/abaplint/issues/74) (parentheses)
- conditions of `FILTER`: [#171](https://github.com/arcanist123/abaplint/issues/171)
- constants as offset or length: [#25](https://github.com/arcanist123/abaplint/issues/25), [#26](https://github.com/arcanist123/abaplint/issues/26), [#27](https://github.com/arcanist123/abaplint/issues/27)
- `ASSIGN` with an offset or length: [#19](https://github.com/arcanist123/abaplint/issues/19), [#20](https://github.com/arcanist123/abaplint/issues/20)
- operands of `&&`: [#9](https://github.com/arcanist123/abaplint/issues/9), [#33](https://github.com/arcanist123/abaplint/issues/33), [#47](https://github.com/arcanist123/abaplint/issues/47), part of [#117](https://github.com/arcanist123/abaplint/issues/117)
- options of string templates: [#38](https://github.com/arcanist123/abaplint/issues/38), [#39](https://github.com/arcanist123/abaplint/issues/39), [#40](https://github.com/arcanist123/abaplint/issues/40), [#41](https://github.com/arcanist123/abaplint/issues/41), [#42](https://github.com/arcanist123/abaplint/issues/42),
  [#102](https://github.com/arcanist123/abaplint/issues/102), [#104](https://github.com/arcanist123/abaplint/issues/104)
- arguments of built-in functions: [#35](https://github.com/arcanist123/abaplint/issues/35), [#72](https://github.com/arcanist123/abaplint/issues/72), [#87](https://github.com/arcanist123/abaplint/issues/87), [#90](https://github.com/arcanist123/abaplint/issues/90),
  [#91](https://github.com/arcanist123/abaplint/issues/91), [#92](https://github.com/arcanist123/abaplint/issues/92), [#105](https://github.com/arcanist123/abaplint/issues/105), the rest of
  [#88](https://github.com/arcanist123/abaplint/issues/88), [#95](https://github.com/arcanist123/abaplint/issues/95), [#96](https://github.com/arcanist123/abaplint/issues/96)
- comparisons: [#7](https://github.com/arcanist123/abaplint/issues/7), [#8](https://github.com/arcanist123/abaplint/issues/8), [#10](https://github.com/arcanist123/abaplint/issues/10), [#12](https://github.com/arcanist123/abaplint/issues/12), and of
  [#32](https://github.com/arcanist123/abaplint/issues/32) the comparison of two structures
- parentheses and work areas: [#73](https://github.com/arcanist123/abaplint/issues/73), [#75](https://github.com/arcanist123/abaplint/issues/75), [#76](https://github.com/arcanist123/abaplint/issues/76), [#77](https://github.com/arcanist123/abaplint/issues/77),
  [#79](https://github.com/arcanist123/abaplint/issues/79)
- index operations on `ANY TABLE`: `INSERT … INDEX` of [#66](https://github.com/arcanist123/abaplint/issues/66); `APPEND` is reported
- table expressions, field symbols and references, each large: [#128](https://github.com/arcanist123/abaplint/issues/128), [#129](https://github.com/arcanist123/abaplint/issues/129), [#130](https://github.com/arcanist123/abaplint/issues/130)
- on their own: [#11](https://github.com/arcanist123/abaplint/issues/11), [#13](https://github.com/arcanist123/abaplint/issues/13), [#34](https://github.com/arcanist123/abaplint/issues/34), [#53](https://github.com/arcanist123/abaplint/issues/53), [#56](https://github.com/arcanist123/abaplint/issues/56),
  [#60](https://github.com/arcanist123/abaplint/issues/60), [#61](https://github.com/arcanist123/abaplint/issues/61), [#80](https://github.com/arcanist123/abaplint/issues/80), [#81](https://github.com/arcanist123/abaplint/issues/81), [#84](https://github.com/arcanist123/abaplint/issues/84),
  [#85](https://github.com/arcanist123/abaplint/issues/85), [#94](https://github.com/arcanist123/abaplint/issues/94), [#98](https://github.com/arcanist123/abaplint/issues/98), [#106](https://github.com/arcanist123/abaplint/issues/106), [#109](https://github.com/arcanist123/abaplint/issues/109),
  [#145](https://github.com/arcanist123/abaplint/issues/145)

**Proposed 2026-11-29**, what is done ticked 2026-12-17. All of it is valid code within milestone 1, checked against
`main` `d69e52223`. Each item goes upstream from `main`; none depends on another.

1. [x] **The result types of the numeric built-in functions**
   ([arcanist123/abaplint#48](https://github.com/arcanist123/abaplint/issues/48)). Fixed by [PR #4875](https://github.com/abaplint/abaplint/pull/4875),
   in 2.120.126, and [PR #4874](https://github.com/abaplint/abaplint/pull/4874) and [PR #4892](https://github.com/abaplint/abaplint/pull/4892), in 2.120.128. Their types are what the compiler
   takes over, in inline declarations (compiler step 6) and in every expression that holds one (step 8):
   - `ipow( )` is always typed `i`. It is expected to calculate in the calculation type: `int8`, `p LENGTH 8
     DECIMALS 0`, `f` or a decimal floating point type for such a base, also inside a calculation (`ipow( base = p
     exp = 2 ) + 1` is typed `i`)
   - `sqrt( )` of a `decfloat16` or `decfloat34` is typed `f`, expected a decimal floating point type
   - `DATA(x) = abs( p ).` keeps the decimals of `p`, expected `p LENGTH 8 DECIMALS 0`
   - `nmax( )`, `nmin( )` and `round( )` are typed `i` and `rescale( )` `f`, whatever the arguments are. Also to be
     worked out: `exp( )`, `log( )`, the trigonometric functions, `sign( )`, `ceil( )`, `floor( )`, `trunc( )` and
     `frac( )`, of every kind of argument
   - the expected types are worked out first, for each function and kind of argument; then one issue on the fork and small PRs, `ipow( )` first
2. [x] **The operand after `EXACT` in a calculation**, the rest of
   [arcanist123/abaplint#17](https://github.com/arcanist123/abaplint/issues/17), free since
   [PR #4849](https://github.com/abaplint/abaplint/pull/4849) is merged: `DATA(x) = EXACT i( 1 ) + p.` was typed `i`.
   [PR #4896](https://github.com/abaplint/abaplint/pull/4896), in 2.120.128
3. [x] [arcanist123/abaplint#24](https://github.com/arcanist123/abaplint/issues/24) a constant with `VALUE IS INITIAL`
   was not read as 0: `s = i+lc_i.` was rejected. [PR #4879](https://github.com/abaplint/abaplint/pull/4879),
   in 2.120.127
4. [x] [arcanist123/abaplint#51](https://github.com/arcanist123/abaplint/issues/51) `CLEAR c WITH NULL.` was reported as
   `"NULL" not found`. [PR #4880](https://github.com/abaplint/abaplint/pull/4880), in 2.120.127
5. [ ] `COMPUTE` with a multiple assignment, `COMPUTE x = y = 3.`, does not parse (found 2026-12-08, arcanist123/abaplint#150):
   the keyword documentation ("COMPUTE") allows it without `EXACT`, the statement matching only `Target = Source`.
   `test/move.test.ts` expects the parser error until abaplint reads it
6. [x] [arcanist123/abaplint#110](https://github.com/arcanist123/abaplint/issues/110) `final(len) = 'xy'.` and
   `data(len) = 'xy'.`, where a data object called `final` or `data` and a data object `len` exist, are expected to
   be subfield accesses (keyword documentation, "FINAL, Inline Declaration for Immutable Variables" and "DATA, Inline
   Declaration"); the parser reads them as `InlineData` and the check reports `Variable name "len" already defined`.
   Found 2026-12-08 with compiler step 11 (`FINAL( )`). [PR #5018](https://github.com/abaplint/abaplint/pull/5018),
   released by 2.120.141
7. [x] [arcanist123/abaplint#111](https://github.com/arcanist123/abaplint/issues/111) `BIT-NOT` written more than once in
   a row (`s = BIT-NOT BIT-NOT a.`, `a BIT-AND BIT-NOT BIT-NOT b`) does not parse: `Source` takes one prefix only.
   The keyword documentation ("Bit Expressions (bit_exp)") allows it any number of times. Found
   2026-12-08 with compiler step 11 (bit expressions). [PR #5099](https://github.com/abaplint/abaplint/pull/5099),
   released by 2.120.146
8. [x] [arcanist123/abaplint#112](https://github.com/arcanist123/abaplint/issues/112) `BIT-NOT bit-set( )` and `BIT-NOT
   boolx( )` next to another operand (`BIT-NOT bit-set( 4 ) BIT-AND a`, `a BIT-AND ( BIT-NOT bit-set( 3 ) )`) are
   reported as "Operator only valid for XSTRING or HEX"; alone they are accepted. `test/bit_expressions.test.ts` leaves
   the form out until the fix is in the patch. Found 2026-12-08 with compiler step 11 (bit expressions).
   [PR #5024](https://github.com/abaplint/abaplint/pull/5024), merged 2026-12-09
9. [x] [arcanist123/abaplint#113](https://github.com/arcanist123/abaplint/issues/113) a text field literal is typed by
   its first token: `DATA(x) = 'it''s'.` is `c LENGTH 5` (expected 4, a doubled quote is one quote) and
   `DATA(x) = 'ab ' & 'c'.` is `c LENGTH 3` (expected 4, the parts joined with the literal operator). Found 2026-12-08
   with compiler step 11 (the literal operator). [PR #5019](https://github.com/abaplint/abaplint/pull/5019), released
   by 2.120.141; `test/literal_operator.test.ts` expects the declared length

Looked at and found nothing else rejected: a sample of the other built-in functions of milestone 1, the string and byte
processing statements, `DESCRIBE FIELD`, the string, byte and bit operators and the template options which read the
session. It is a sample, not every operand kind, and the types they give were looked at for inline declarations only.
Of [arcanist123/abaplint#44](https://github.com/arcanist123/abaplint/issues/44), an operand in parentheses and
`CONV i( )` are expected to be errors, as abaplint reports them; a method call is still open.

**Done 2026-11-29: the format options of string templates** (priority set 2026-11-28). Found with the tests of the options. Only the valid code that
does not parse is fixed in abaplint (layer 1, see "Two layers"), as a PR upstream which then goes into the patch:
- [x] [arcanist123/abaplint#37](https://github.com/arcanist123/abaplint/issues/37) valid options that do not parse:
  `CASE`, `ZERO`, `XSD`, `DATE` and `TIME` only parse as the single option of an embedded expression
  (`{ c WIDTH = 10 PAD = 'x' CASE = UPPER }`, `{ i SIGN = LEFTPLUS ZERO = NO }` fail), `SIGN` and `ZERO` have no
  dynamic form (`SIGN = (k)`), and the dynamic form takes no negative number (`ALIGN = (-1)`). 797 test cases needed
  it. Which combinations exclude each other is a matter of the check, not of the parser. Fixed by
  [PR #4853](https://github.com/abaplint/abaplint/pull/4853), merged 2026-11-29, not released yet, in the patch: also the dynamic form
  of `STYLE`, `ALPHA` and `XSD`, `(+1)`, and references for the data object of a dynamic option. The parser no longer
  rejects options which exclude each other
  ([arcanist123/abaplint#40](https://github.com/arcanist123/abaplint/issues/40),
  [#41](https://github.com/arcanist123/abaplint/issues/41))
- [x] [arcanist123/abaplint#43](https://github.com/arcanist123/abaplint/issues/43) valid code that is rejected, found
  with the test cases (2026-11-29): `EXPONENT` with `STYLE = SCIENTIFIC` on `i`, `int8` and `p`,
  and `EXPONENT` on an arithmetic expression or a numeric function that is neither `f` nor decimal floating point.
  310 compiled test cases needed it. Fixed by [PR #4857](https://github.com/abaplint/abaplint/pull/4857), merged 2026-11-29, in the patch
  (2026-11-29): with `STYLE = SCIENTIFIC`, a dynamic `STYLE` included, every numeric type takes `EXPONENT`, and
  without `STYLE` so do arithmetic expressions and numeric built-in functions. The issue is closed (2026-11-29).
  Expected behaviour not worked out yet: [arcanist123/abaplint#44](https://github.com/arcanist123/abaplint/issues/44)
  (`EXPONENT` without `STYLE` on an operand in parentheses, a method call or a constructor expression)
- [x] [arcanist123/abaplint#45](https://github.com/arcanist123/abaplint/issues/45) worked out 2026-11-29, no valid code
  rejected: every numeric built-in function takes `DECIMALS`, `STYLE` and `EXPONENT` whatever its arguments are, and a
  numeric text `n` takes none of them (the accepted cases are in #39)

The invalid code that abaplint accepts gets no abaplint PR and no layer 2 check: since 2026-11-29 its result is
undefined (see "Two layers"). The issues stay open, as the record of the cases. #38 and #39 also hold those of
`DECIMALS`, `STYLE`, `EXPONENT`, `TIMESTAMP` and `TIMEZONE` (2026-11-29):
- [arcanist123/abaplint#38](https://github.com/arcanist123/abaplint/issues/38) invalid values accepted: a data
  object, a literal, a built-in function or an arithmetic expression where a keyword is expected (`ALIGN = c`,
  `ALIGN = 1`, `ZERO = abap_true`, `ALIGN = abs( i )`), `PAD` of a type other than `c` and `string` or as an
  expression, a `utclong` as `WIDTH` or as a dynamic value
- [arcanist123/abaplint#39](https://github.com/arcanist123/abaplint/issues/39) `SIGN` and `ZERO` on an operand
  that is not numeric (also a text literal and a generic operand such as `TYPE data`), and `ALPHA` with `ALIGN` or
  `PAD`, are accepted
- [arcanist123/abaplint#40](https://github.com/arcanist123/abaplint/issues/40) `XSD` with an option it excludes is
  accepted, since PR #4853 makes it parse
- [arcanist123/abaplint#41](https://github.com/arcanist123/abaplint/issues/41) date, time and time stamp options
  with options they exclude are accepted, since PR #4853 makes them parse
- [arcanist123/abaplint#42](https://github.com/arcanist123/abaplint/issues/42) `CURRENCY`, `DECIMALS`, `NUMBER`
  and `COUNTRY` with options they exclude are accepted, on `main` already
- [arcanist123/abaplint#87](https://github.com/arcanist123/abaplint/issues/87) `sin( )` and the other trigonometric
  and hyperbolic functions of a decimal floating point number, `line_index( )` of an index read and `CONV #( )` in a
  string template are accepted

**Done 2026-11-28: `COMPUTE` upstream** (priority set the same day). abaplint's syntax check skipped the statement,
so valid code in it got no types or references (see "Open, layer 1" under "Syntax checks to move out of the
compiler"). [PR #4844](https://github.com/abaplint/abaplint/pull/4844) adds a `Compute` handler that checks the
statement as the assignment it stands for; merged 2026-11-28, in 2.120.125, the pin since then. The compiler's own
items came next.

**Done 2026-11-28: the compiler's last syntax checks are in layer 2 or gone** (priority set 2026-11-27, revised the
same day by "Two layers"; see "Syntax checks to move out of the compiler"). Three moved to `src/check/`:
`CONTINUE` outside a loop, static bounds of `n`, `d`, `t`, and more than 31 digits. Three went, since 2.120.123
reports every form the lowering checked: a `utclong` in a calculation, a subfield of a `utclong` and a static
length of 0. The PRs written for them stay open upstream. The waiting PRs
[arcanist123/abaplint#14](https://github.com/arcanist123/abaplint/pull/14) and
[arcanist123/abaplint#21](https://github.com/arcanist123/abaplint/pull/21) are closed (2026-11-28), and no PR is
written for [arcanist123/abaplint#61](https://github.com/arcanist123/abaplint/issues/61) (more than 31 digits).

The lowering has no syntax check left; what it refuses beyond the findings of both layers is what it does not
compile yet. That includes a subfield of a numeric type: `i+0`, `i(*)` and `i(4)`, valid with
[PR #4830](https://github.com/abaplint/abaplint/pull/4830), in 2.120.123, and `p(5)` are refused as not supported
yet, not as syntax errors (2026-11-28).

Valid code mistyped: [arcanist123/abaplint#16](https://github.com/arcanist123/abaplint/issues/16), a data element of
data type `UTCL` typed `c LENGTH 27`, is fixed by [PR #4832](https://github.com/abaplint/abaplint/pull/4832), in
2.120.123.

Open abaplint issues beyond the compiler's scope wait for the compiler step that needs them (see "Later"). The operand
checks of `IS INITIAL` and of the string and byte operators
([arcanist123/abaplint#82](https://github.com/arcanist123/abaplint/issues/82),
[arcanist123/abaplint#83](https://github.com/arcanist123/abaplint/issues/83),
[#4802](https://github.com/abaplint/abaplint/issues/4802)) are no longer needed as upstream PRs since 2026-11-29: only
#4802 is released. [PR #4862](https://github.com/abaplint/abaplint/pull/4862), merged 2026-11-29, takes the valid code of that work upstream: a numeric function after
`CS` and after the byte operators, and `CS` with an operand typed `simple`.

Valid code rejected: the cases found with the inventory of non-Unicode-only forms (2026-11-28) are open,
[arcanist123/abaplint#29](https://github.com/arcanist123/abaplint/issues/29) to
[#31](https://github.com/arcanist123/abaplint/issues/31) (see "Later"; #30 and #31 are fixed in 2.120.146; #28 is closed, as abaplint no longer rejects that
code), and `BIG ENDIAN` of `OPEN DATASET`
([arcanist123/abaplint#54](https://github.com/arcanist123/abaplint/issues/54)). None affects milestone 1, so they are
out of scope until it is reached: no tests and no fixes (see "Rules").

The last case that abap2go ran into, a static offset or length beyond a `c` or
`x` field while the other one is a variable (`c+5(off)`, `c+off(6)` with `c TYPE c LENGTH 5`,
[#4742](https://github.com/abaplint/abaplint/issues/4742)), is fixed by
[PR #4759](https://github.com/abaplint/abaplint/pull/4759), in 2.120.121: ABAP is expected to accept it and to decide
at run time (`CX_SY_RANGE_OUT_OF_BOUNDS`), while a constant counts as static.

[#4726](https://github.com/abaplint/abaplint/issues/4726) is fixed by
[PR #4727](https://github.com/abaplint/abaplint/pull/4727), in 2.120.121.

Valid code mistyped, both merged 2026-11-29: an inline declaration from a signed or parenthesised calculation
([arcanist123/abaplint#36](https://github.com/arcanist123/abaplint/issues/36),
[PR #4863](https://github.com/abaplint/abaplint/pull/4863)) and from a calculation with a character-like operand
([arcanist123/abaplint#22](https://github.com/arcanist123/abaplint/issues/22),
[PR #4851](https://github.com/abaplint/abaplint/pull/4851)). Before them, a number literal beyond the range of `i` typed
`i` ([#4736](https://github.com/abaplint/abaplint/issues/4736)), is fixed by
[PR #4737](https://github.com/abaplint/abaplint/pull/4737), in 2.120.121: such a literal is expected to be a `p` without
decimals, of length 8 for up to 15 digits (leading zeros not counted) and length 16 above. The compiler types number
literals itself, with the same lengths.

Valid code mistyped, found 2026-12-06 when inline declarations were compiled (10 test cases differ by them):
- [x] [arcanist123/abaplint#99](https://github.com/arcanist123/abaplint/issues/99) an inline declaration from a
  calculation with `b`, `s`, `x` or `xstring` operands is typed with the operand's type instead of `i`, and `**` with
  a decimal floating point operand is typed `f`. [PR #4967](https://github.com/abaplint/abaplint/pull/4967), in
  2.120.137
- [x] [arcanist123/abaplint#100](https://github.com/arcanist123/abaplint/issues/100) an inline declaration from
  `d+0(8)`, `d(8)`, `t+0(6)` or `t(6)` is typed `n` instead of the type of the field.
  [PR #4968](https://github.com/abaplint/abaplint/pull/4968), in 2.120.137

Valid code mistyped and rejected, found 2026-12-06 with the data elements of compiler step 6 (fields typed through a
data element of every built-in dictionary type):
- [x] [arcanist123/abaplint#101](https://github.com/arcanist123/abaplint/issues/101) the built-in dictionary types
  that are not mapped to the ABAP type the keyword documentation gives them. `FLTP`, `DECFLOAT16`, `DECFLOAT34` and
  the `DF16_RAW`/`DF34_RAW` forms resolve to abaplint's own `FloatingPointType` (```f LENGTH n```), which the dump
  writes as `other`, so the compiler refuses such a field. `DF16_DEC`/`DF34_DEC` resolve to `p`, so a field is
  compiled with the wrong type and nothing reports it. `ACCP` resolves to `c` instead of `n`. `D16N` and `D34N`, the
  codes of `DECFLOAT16` and `DECFLOAT34`, are unknown. `FloatingPointType` was built on upstream by #4871 and #4891,
  which map it to `f`, or to `decfloat34` at length 34, inside calculations, so `DF16_RAW` calculates in `f`. The open
  question, whether `FloatingPointType` is to stay a type of its own, is upstream as
  [#4972](https://github.com/abaplint/abaplint/issues/4972), with the two ways to fix it. `ACCP` and
  `D16N`/`D34N` went as a PR of their own, [PR #4970](https://github.com/abaplint/abaplint/pull/4970), in 2.120.137;
  the rest is option A of #4972, [PR #4978](https://github.com/abaplint/abaplint/pull/4978), in 2.120.137. The obsolete `DF16_SCL`, `DF34_SCL` and `PREC` may stay refused

### Invalid syntax to fix, without a check in the compiler

Found 2026-11-26, with 2.120.120 and the patch. Since 2026-11-27 these belong to layer 2 (see "Two layers"): each
one is ported to a check in `src/check/`, and its fix leaves the patch once the port lands. The entries stay until
then, as the record of what each fix covers.

Released in abaplint since, outside the waiting PRs named below (ticked 2026-12-17):
- arcanist123/abaplint#63: [PR #4895](https://github.com/abaplint/abaplint/pull/4895), in 2.120.128
- arcanist123/abaplint#64: [PR #5100](https://github.com/abaplint/abaplint/pull/5100), in 2.120.146
- arcanist123/abaplint#65: [PR #5125](https://github.com/abaplint/abaplint/pull/5125), in 2.120.146
- arcanist123/abaplint#71: [PR #5114](https://github.com/abaplint/abaplint/pull/5114), in 2.120.146
- arcanist123/abaplint#82: [PR #5122](https://github.com/abaplint/abaplint/pull/5122), in 2.120.146
- arcanist123/abaplint#83: [PR #5123](https://github.com/abaplint/abaplint/pull/5123), in 2.120.146

- [x] [arcanist123/abaplint#63](https://github.com/arcanist123/abaplint/issues/63) an arithmetic expression after `WHEN`
  (`WHEN a + 1`, `WHEN ipow( base = a exp = 2 )`, `WHEN abs( a + 0 )`) is accepted, while ABAP is expected to allow only
  a data object or a built-in function of one there. The build still refuses them, as operands it does not compile. Fix
  in [PR #4761](https://github.com/abaplint/abaplint/pull/4761), set to draft by the maintainer since it was stacked on
  [PR #4741](https://github.com/abaplint/abaplint/pull/4741), and closed 2026-11-29 for the open pull request limit (see
  "Waiting PRs on the fork"); ported to layer 2. It also rejects `abs( ( b ) )` and `abs( val = b )` after `WHEN`
- [x] [arcanist123/abaplint#64](https://github.com/arcanist123/abaplint/issues/64) `CASE ( a ).` and `WHEN ( b ).`,
  parentheses around a single operand (also `( abs( a ) )`, `( ( a ) )`, `( sy-index )`), are accepted, while ABAP is
  expected to reject them; the compiler compiles `CASE ( a ).` as without them. `CASE ( a + 1 ).` is valid. Fixed in
  waiting PR [arcanist123/abaplint#1](https://github.com/arcanist123/abaplint/pull/1), in the patch: after `CASE`
  parentheses only around a calculation (an arithmetic or bit expression, or a numeric built-in function of a calculated
  argument, `( abs( a + 1 ) )`), after `WHEN` none. Not covered: parentheses inside a string expression after `CASE`,
  `( c ) && s`, part of [#4771](https://github.com/abaplint/abaplint/issues/4771)
- [x] [arcanist123/abaplint#65](https://github.com/arcanist123/abaplint/issues/65) parentheses around a single operand
  as the argument of `strlen( )`, or of `abs( )` in a comparison, are accepted, while ABAP is expected to reject them
  (`i = abs( ( i ) ).` is valid). Fixed in two parts:
  - [PR #4768](https://github.com/abaplint/abaplint/pull/4768), in 2.120.122: no parentheses in a
    character-like, byte-like, table or `utclong` argument of a built-in function, also inside `&&`. Not covered: `bit`
    of `boolx( )` ([arcanist123/abaplint#72](https://github.com/arcanist123/abaplint/issues/72)). `sep` of
    `from_mixed( )` is covered since [PR #4773](https://github.com/abaplint/abaplint/pull/4773) (see "Backlog"). After
    `WHEN`, `strlen( ( s ) )` is reported twice, also by #4761
  - waiting PR [arcanist123/abaplint#3](https://github.com/arcanist123/abaplint/pull/3), in the patch: in a comparison,
    a `WHERE` condition and after `CASE`, no parentheses around a data object as the argument of a numeric function,
    unless an operand of the comparison is calculated (`IF abs( ( i ) ) = j + 1.` is valid)
- [x] [#4750](https://github.com/abaplint/abaplint/issues/4750) a parameter name for the argument of `abs( )`,
  `abs( val = i )`, was accepted. Fixed by [PR #4767](https://github.com/abaplint/abaplint/pull/4767), in
  2.120.122: the same for every built-in function with one unnamed argument (`strlen( )`, `lines( )`,
  `sqrt( )` and the others), except `boolc( )`, whose argument is a logical expression. After `WHEN`, `abs( val = b )`
  is reported twice, also by #4761
- [x] [arcanist123/abaplint#71](https://github.com/arcanist123/abaplint/issues/71) after `WHEN`, `&&`, string templates,
  built-in functions with a character-like result (`condense( )`, `to_upper( )`, `substring( )`, `boolc( )`,
  `xsdbool( )`), bit expressions and table expressions (`tab[ 1 ]`) are accepted, while ABAP is expected to reject them.
  The same forms after `CASE`, `'a' & 'b'` and an expression inside a constructor expression are valid. Fixed in waiting
  PR [arcanist123/abaplint#2](https://github.com/arcanist123/abaplint/pull/2), on top of `case-parentheses-4748`, in the
  patch: after `WHEN` no string, bit or table expression, and no built-in function with a non-numeric result. Not
  covered: `bit-set( )` and `boolx( )`, which did not parse at all
  ([#4764](https://github.com/abaplint/abaplint/issues/4764)). With
  [PR #4766](https://github.com/abaplint/abaplint/pull/4766) they parse as their own forms in `Source`, not as method
  calls, so the check after `WHEN` does not see them and accepts them
  - [ ] follow-up once #2 is upstream (#4766 is merged): reject `bit-set( )` and `boolx( )` after `WHEN`
- [x] [#4771](https://github.com/abaplint/abaplint/issues/4771) parentheses around a single operand as an operand of
  `&&` (also after `CASE`), as the embedded expression of a string template, in a constructor expression (`CONV`, a
  `VALUE` row, `THEN`, `ELSE`, `NEXT`) and as the source of `APPEND` and `INSERT` were accepted, while ABAP is expected
  to reject them. `s = ( s ).`, `|{ ( i + 1 ) }|` and `APPEND ( i + 1 ) TO itab.` are valid. The compiler reads
  parentheses around a single data object as nothing (`unparenthesized` in `src/lower_arith.ts`), so it relies on
  abaplint here. Fixed by [PR #4774](https://github.com/abaplint/abaplint/pull/4774), in 2.120.122. Not covered: `NEW`
  ([arcanist123/abaplint#74](https://github.com/arcanist123/abaplint/issues/74)), `MODIFY`, `COLLECT`, `READ TABLE` and
  `DELETE TABLE` ([arcanist123/abaplint#75](https://github.com/arcanist123/abaplint/issues/75)), see "Later"
- [x] [arcanist123/abaplint#82](https://github.com/arcanist123/abaplint/issues/82) operands of `CO`, `CN`, `CA`, `NA`,
  `CS`, `NS`, `CP` and `NP` that are not character-like (`i CO c`, `c CP 5`) are accepted. Fixed in two waiting PRs,
  both in the patch:
  - [arcanist123/abaplint#4](https://github.com/arcanist123/abaplint/pull/4): both operands are character-like. On the
    right only, a numeric built-in function of a data object stays valid (`c CO strlen( s )`); the compiler is to refuse
    that form. Not covered: `WHERE` conditions
    ([arcanist123/abaplint#85](https://github.com/arcanist123/abaplint/issues/85))
  - [arcanist123/abaplint#6](https://github.com/arcanist123/abaplint/pull/6): that function is not valid after a
    character-like expression on the left (`s && s CO strlen( s )`). Not covered: parentheses and other comparison
    operators there, arcanist123/abaplint#7 and #8 (see "Later")
- [x] [arcanist123/abaplint#83](https://github.com/arcanist123/abaplint/issues/83) operands of `BYTE-…`, `O`, `Z` and
  `M` that are not byte-like (`c BYTE-CO x`, `x O '01'`) are accepted. Fixed in waiting PR
  [arcanist123/abaplint#5](https://github.com/arcanist123/abaplint/pull/5), in the patch, with the same exception for a
  numeric built-in function on the right, here not after a bit expression on the left. Not covered: `WHERE` conditions
  - [ ] follow-up once #5 is on a `main` with #4766: tests for `bit-set( )` and `boolx( )` as bit expressions
- [ ] [#4802](https://github.com/abaplint/abaplint/issues/4802) a calculation before `IS [NOT] INITIAL` is accepted.
  Fixed in [PR #4811](https://github.com/abaplint/abaplint/pull/4811), in 2.120.123: no arithmetic, string or bit
  expression and no string template, also in parentheses; of the built-in functions only the numeric and length
  functions and `lines( )`, of a data object, and those with a `utclong` result (`utclong_add( )` also with a calculated
  argument). `abs( ( i ) )` is left to arcanist123/abaplint#65. It went upstream although it changes `compare.ts`: the
  logic is in a file of its own, `_initial_operand.ts`, and no open PR changes the same lines
  - [ ] follow-up once #3 is upstream: use `BuiltInCall.isDataObject` and `_parentheses.ts` there instead of its own
    copies

### Waiting PRs on the fork

This section is no longer updated (2026-11-29): open waiting PRs are linked in the tracking issue. It records the
chain of checks as it stood.

Fixes that need the code of an open upstream PR (see "How a fix gets in"): open PRs on
[arcanist123/abaplint](https://github.com/arcanist123/abaplint/pulls), never merged there, all in the patch. Listed by
`gh pr list -R arcanist123/abaplint`; in order, each chain from the bottom up. Since 2026-11-27 (see "Two layers")
the ones below, which add checks for invalid code, are ported to layer 2 instead of going up; each is closed once its
port lands. New waiting PRs are only for layer 1 fixes.

Chain on `when.ts` and `compare.ts`. [PR #4741](https://github.com/abaplint/abaplint/pull/4741) under it is merged (2026-11-29), but since these only add checks, none
goes up. #4761 and #1 to #3 are ported to layer 2, so they can be closed; #4 to #6 are not ported (2026-11-29) and are
out of the patch.

| Order | PR | Branch | Base | Fixes |
|---|---|---|---|---|
| 1 | [abaplint#4761](https://github.com/abaplint/abaplint/pull/4761) (upstream, closed 2026-11-29) | `case-when-arithmetic-4747` | upstream `main`, still with the #4741 commits | [arcanist123/abaplint#63](https://github.com/arcanist123/abaplint/issues/63) |
| 2 | [arcanist123/abaplint#1](https://github.com/arcanist123/abaplint/pull/1) | `case-parentheses-4748` | `case-when-arithmetic-4747` | [arcanist123/abaplint#64](https://github.com/arcanist123/abaplint/issues/64) |
| 3 | [arcanist123/abaplint#2](https://github.com/arcanist123/abaplint/pull/2) | `when-string-bit-table-4762` | `case-parentheses-4748` | [arcanist123/abaplint#71](https://github.com/arcanist123/abaplint/issues/71) |
| 4 | [arcanist123/abaplint#3](https://github.com/arcanist123/abaplint/pull/3) | `comparison-argument-parentheses-4749` | `when-string-bit-table-4762` | [arcanist123/abaplint#65](https://github.com/arcanist123/abaplint/issues/65), the rest after #4768 |
| 5 | [arcanist123/abaplint#4](https://github.com/arcanist123/abaplint/pull/4) | `string-operator-operands-4799` | `comparison-argument-parentheses-4749` | [arcanist123/abaplint#82](https://github.com/arcanist123/abaplint/issues/82) |
| 6 | [arcanist123/abaplint#5](https://github.com/arcanist123/abaplint/pull/5) | `byte-operator-operands-4800` | `string-operator-operands-4799` | [arcanist123/abaplint#83](https://github.com/arcanist123/abaplint/issues/83) |
| 7 | [arcanist123/abaplint#6](https://github.com/arcanist123/abaplint/pull/6) | `string-expression-numeric-function-4799` | `byte-operator-operands-4800` | [arcanist123/abaplint#82](https://github.com/arcanist123/abaplint/issues/82), the rest after #4 |

#4761 was opened stacked before this rule and closed on 2026-11-29 for the open pull request limit, its branch kept.

Closed 2026-11-28, since the compiler refuses their cases itself:
[arcanist123/abaplint#14](https://github.com/arcanist123/abaplint/pull/14) (`CONTINUE` outside a loop, a copy of
[PR #4653](https://github.com/abaplint/abaplint/pull/4653) by another author, on `retry-outside-catch-4723`) and
[arcanist123/abaplint#21](https://github.com/arcanist123/abaplint/pull/21) (static bounds of `n`, `d` and `t`, rebased
onto 2.120.123 first, branch `substring-bounds-ndt-4746`). Both branches stay on the fork.

### Syntax checks to move out of the compiler

The lowering had syntax checks of its own. Since 2026-11-27 they move to layer 2 (see "Two layers"), not out of
abap2go: each one goes to `src/check/`, and is removed only once an abaplint release reports the case in every
form. Since 2026-11-28 the lowering has none left. The list below records what abaplint reports and what it does
not. Compared on 2026-11-26 with 2.120.120 and the patch, the last six on 2026-11-28 with 2.120.123 and the patch.

Removed that day, since abaplint reports them:
- `RETURN`, `EXIT`, `CONTINUE` and `CHECK` leaving a `CLEANUP` block, a subfield of a string as a target, and
  `strlen( )` of an argument that is not character-like (reported by the release)
- `RETRY` outside a `CATCH` block ([#4723](https://github.com/abaplint/abaplint/issues/4723),
  [PR #4739](https://github.com/abaplint/abaplint/pull/4739), in the patch)
- `CATCH` of an interface or of a class not derived from `CX_ROOT`
  ([#4725](https://github.com/abaplint/abaplint/issues/4725),
  [PR #4740](https://github.com/abaplint/abaplint/pull/4740), in 2.120.121)
- a comparison of kinds without a comparison type, `d = t` or `utclong = i`
  ([#4728](https://github.com/abaplint/abaplint/issues/4728)), and a non-numeric operand compared with an arithmetic
  expression ([#4738](https://github.com/abaplint/abaplint/issues/4738);
  both [PR #4741](https://github.com/abaplint/abaplint/pull/4741), in the patch)

Removed that day, since it was no syntax error: a `TRY` without `CATCH` or `CLEANUP` is expected to give only a
warning. [#4724](https://github.com/abaplint/abaplint/issues/4724), which asked abaplint to report it, is closed.

Removed 2026-11-27, since abaplint reports them:
- in a class, `CASE` without any `WHEN`, or with statements before the first one
  ([#4744](https://github.com/abaplint/abaplint/issues/4744),
  [PR #4784](https://github.com/abaplint/abaplint/pull/4784), in 2.120.123). A macro call, an `INCLUDE` or an
  enhancement before the first `WHEN` is not reported, as it might supply the `WHEN`; the compiler supports none of
  these in a class
- a subfield of a type without subfields (`i+1(1)`), except of a `utclong` (below)
- static bounds outside a `c` or `x` field (`c+5`, `c+4(2)`); `n`, `d` and `t` are below
- a missing, unknown or repeated argument of `abs( )`, `sqrt( )`, `ipow( )` or `strlen( )`

Moved to layer 2 on 2026-11-28, since abaplint does not report them; each goes once a release does:
- [x] `CONTINUE` outside a loop, in every processing block (abaplint's finding since 2.120.127, the layer 2 check is
  gone, 2026-11-30): issue
  [#3660](https://github.com/abaplint/abaplint/issues/3660), with
  [PR #4653](https://github.com/abaplint/abaplint/pull/4653) of another author open (updated 2026-11-27). Its copy,
  waiting PR [arcanist123/abaplint#14](https://github.com/arcanist123/abaplint/pull/14), is closed (2026-11-28)
- [x] [arcanist123/abaplint#61](https://github.com/arcanist123/abaplint/issues/61) a number literal of more than 31
  digits (`src/check/literals.ts`), also in a `VALUE` addition, which `Constant.runSyntax` does not see. Leading zeros
  are expected to count and the sign not; the lowering used to strip leading zeros before counting
- [x] [arcanist123/abaplint#62](https://github.com/arcanist123/abaplint/issues/62) static bounds outside a flat field of
  type `n`, `d` or `t`, `d+8`, `n(6)` (abaplint's finding since 2.120.146, the layer 2 check is gone, 2026-12-14), by the rules abaplint applies to `c` and `x`: with a
  variable offset or length the other one is not checked against the field. Unlike abaplint for `c` and `x`, a constant
  as offset or length counts as static, as it is expected to, and a component of a structure is checked. Field symbols
  and generic `n` parameters are not checked. Waiting PR
  [arcanist123/abaplint#21](https://github.com/arcanist123/abaplint/pull/21) is closed (2026-11-28)

Removed 2026-11-28, since 2.120.123 reports every form the lowering checked; their tests expect abaplint's finding:
- [x] [#4729](https://github.com/abaplint/abaplint/issues/4729) `utclong` in an arithmetic expression, `u + 1`.
  Fixed in [PR #4828](https://github.com/abaplint/abaplint/pull/4828), in 2.120.123: arithmetic expressions and
  signs, `+=`, `-=`, `*=` and `/=` (also after `NEXT`), `ADD`, `SUBTRACT`, `MULTIPLY`, `DIVIDE`, `nmax( )` and
  `nmin( )`, in assignments, conditions, `CASE`, `DO … TIMES`, `CONV`, templates and inline declarations. The
  comparison `u = i + 1` is reported by [PR #4741](https://github.com/abaplint/abaplint/pull/4741). A dictionary
  type `UTCL` is covered since [PR #4832](https://github.com/abaplint/abaplint/pull/4832). Not covered: an operand
  after a constructor expression (see "Backlog"), and `COMPUTE` (below). #4828 only says "part of #4729": #4741 is
  merged too, and the issue is closed (2026-11-29)
- [x] [#4730](https://github.com/abaplint/abaplint/issues/4730) a subfield of length 0 of a flat field, `c+1(0)`.
  Fixed in [PR #4829](https://github.com/abaplint/abaplint/pull/4829), in 2.120.123: a literal length of 0 on a `c`,
  `n`, `d`, `t` or `x` field, a structure, and the generic types `c`, `n`, `x`, `clike`, `csequence`, `xsequence`
  and `simple`. A `string`, an `xstring`, `any` and `data` stay valid, and so are two positions: the source of
  `ASSIGN` (`ASSIGN c+1(0) TO <fs>.`) and the target of `WRITE … TO`. Not covered: a constant of value 0 as the
  length (arcanist123/abaplint#18, see "Later")
- [x] [#4745](https://github.com/abaplint/abaplint/issues/4745) a subfield of a `utclong`, `s = u+1(1)`, `u(1) = s`.
  Fixed in [PR #4828](https://github.com/abaplint/abaplint/pull/4828), in 2.120.123, also for a field symbol of
  type `utclong` and a dictionary type `UTCL`. The offset `0` and the length `*` take the whole field and stay
  valid (`u+0`, `u(*)`, `u+0(*)`); the lowering, which refused them as syntax errors, now refuses the length `*` as
  not compiled yet

Open, layer 1: abaplint parses `COMPUTE` into the right tree (a `Compute` statement with its `Target` and `Source`),
but its syntax check has no handler for the statement and skips it. Nothing in it is resolved or typed: valid code
such as `COMPUTE r = i + 1.` gets no references and no types, where `r = i + 1.` gets a write to `r` and a read of
`i`. As a consequence, `COMPUTE r = zzz + 1.` with an unknown `zzz`, `COMPUTE r = u + 1.` with a `utclong` and
`COMPUTE s = c5(0).` are accepted, while ABAP is expected to reject each of them. Valid code left untyped is a layer 1
defect, so the fix goes upstream: a handler that checks `COMPUTE` (with or without `EXACT`) as the assignment it
stands for, in [PR #4844](https://github.com/abaplint/abaplint/pull/4844) (in 2.120.125).
No layer 2 check is written for it, since layer 2 cannot type a statement on its own. The compiler does not compile
`COMPUTE` yet and refuses it as not supported; it needs the fix before it does.

Dropped 2026-11-27, since it is no syntax error: a `utclong` value after `WHEN` when the operand of `CASE` is an
arithmetic expression, `CASE i + 1. WHEN u.`, is expected to be valid, unlike `CASE i. WHEN u.`, so abaplint is right
to accept it. The refusal in `src/lower_cond.ts` is a form the compiler does not compile yet, not a syntax check.

## Later: with the compiler step that needs it

The compiler steps are those of the current milestone ([compiler_roadmap.md](compiler_roadmap.md)). When a step starts, its valid ABAP comes
first.

Valid ABAP that abaplint mistypes, fails to parse or rejects:

| Issue | What | Pick up with |
|---|---|---|
| [arcanist123/abaplint#29](https://github.com/arcanist123/abaplint/issues/29) | **fixed**, [PR #5021](https://github.com/abaplint/abaplint/pull/5021). a move of an `x`, `xstring` or `i` field into a flat character-like structure is reported as incompatible: valid code rejected | structure assignments |
| [arcanist123/abaplint#68](https://github.com/arcanist123/abaplint/issues/68) | `NEW lcl( )->attr = 1.` gives "Not an object reference, target" for any attribute | objects and `NEW` |
| [arcanist123/abaplint#78](https://github.com/arcanist123/abaplint/issues/78) | **merged as [PR #5161](https://github.com/abaplint/abaplint/pull/5161)**, not released yet. `NEW` with `LET`, `FOR`, `BASE`, `LINES OF` or default components in front of table rows does not parse | objects and `NEW` |
| [arcanist123/abaplint#57](https://github.com/arcanist123/abaplint/issues/57) | **fixed**, [PR #5022](https://github.com/abaplint/abaplint/pull/5022). `CORRESPONDING`: `APPENDING`, `EXACT`, lookup table and `MAPPING ... DEFAULT` not parsed (nested `MAPPING` is merged, [PR #4688](https://github.com/abaplint/abaplint/pull/4688)) | structures and `CORRESPONDING` |
| [arcanist123/abaplint#69](https://github.com/arcanist123/abaplint/issues/69) | `INSERT itab.`, the short form for a table with a header line, parses as InsertDatabase (context-free parser). Putting it in the InsertInternal grammar is a design question for the abaplint maintainer | tables with a header line, if they are compiled |

Invalid ABAP that abaplint accepts (not fixed in abaplint since 2026-11-29, see "Two layers"):

| Issue | What | Pick up with |
|---|---|---|
| [arcanist123/abaplint#84](https://github.com/arcanist123/abaplint/issues/84) | `IN` with a right operand that is not a ranges table (`i IN c`, another line type, `( r )`, `VALUE #( )`), and an arithmetic expression before a table with a character-like `low`, are accepted | predicates and operators, `IN` once ranges tables are compiled |
| [arcanist123/abaplint#85](https://github.com/arcanist123/abaplint/issues/85) | non-character operands of `CO` to `NP` in a `WHERE` condition of an internal table (`LOOP AT`, `DELETE`, `MODIFY`, `FOR`) are accepted: `ComponentCompare` checks no operand types. A numeric built-in function on the right is expected to be an error there too. The byte operators are not checked there either, their expected behaviour is not worked out | predicates and operators |
| [arcanist123/abaplint#60](https://github.com/arcanist123/abaplint/issues/60) | the literal of a `VALUE` addition that does not convert to a numeric type (`DATA i TYPE i VALUE 'abc'.`, a number outside the range) is accepted. A move of such a literal (`i = 'abc'.`) is expected to give only a warning: valid code, the conversion fails at run time | checked in layer 2 (2026-11-28, `src/check/value.ts`) |
| [arcanist123/abaplint#52](https://github.com/arcanist123/abaplint/issues/52) | **fixed**, [PR #5053](https://github.com/abaplint/abaplint/pull/5053), in 2.120.143. an assignment between flat structures with non-matching fragment views is accepted | structure assignments |
| [arcanist123/abaplint#32](https://github.com/arcanist123/abaplint/issues/32) | **moves and comparisons with a field fixed**, [PR #5057](https://github.com/abaplint/abaplint/pull/5057), in 2.120.143; the comparison of two structures is left. a move or comparison between a structure and a field, and a comparison between two structures, whose fragment views do not match (`c = s.` with a numeric component in `s`) are accepted | structure assignments, with arcanist123/abaplint#52 |
| [arcanist123/abaplint#33](https://github.com/arcanist123/abaplint/issues/33) | a structure as an operand of `&&`, also a character-like one, is accepted | `&&` and string templates |
| [arcanist123/abaplint#34](https://github.com/arcanist123/abaplint/issues/34) | `DO ... VARYING` and `WHILE ... VARY` without `RANGE` are accepted where the two fields are not components of one structure | `DO ... VARYING`, once structures are compiled |
| [arcanist123/abaplint#35](https://github.com/arcanist123/abaplint/issues/35) | `BIT-NOT` and `xstrlen( )` of an operand that is not byte-like are accepted | milestone steps 8 and 9 |
| [arcanist123/abaplint#73](https://github.com/arcanist123/abaplint/issues/73) | parentheses around an actual parameter of a method are accepted when the formal parameter is character-like, a date, a table or of type `data`; with a numeric parameter they are valid | method calls with parameters |
| [arcanist123/abaplint#74](https://github.com/arcanist123/abaplint/issues/74) | parentheses around a single operand in `NEW`. A check has to cover the forms of [arcanist123/abaplint#78](https://github.com/arcanist123/abaplint/issues/78) too once they parse | objects and `NEW` |
| [arcanist123/abaplint#75](https://github.com/arcanist123/abaplint/issues/75) | parentheses around the work area of `MODIFY`, `COLLECT`, `READ TABLE` and `DELETE TABLE`, and a calculation there for the last three | internal tables |
| [arcanist123/abaplint#79](https://github.com/arcanist123/abaplint/issues/79) | a built-in function as the work area of `COLLECT`, `READ TABLE` and `DELETE TABLE` | internal tables |
| [arcanist123/abaplint#76](https://github.com/arcanist123/abaplint/issues/76) | parentheses around a single operand as the whole source of an inline declaration | inline declarations |
| [arcanist123/abaplint#77](https://github.com/arcanist123/abaplint/issues/77) | parentheses around a string expression or a string template | `&&` and string templates |
| [arcanist123/abaplint#7](https://github.com/arcanist123/abaplint/issues/7) | in a comparison with a string expression, a string template or a string function, parentheses around a single operand on either side (`s && s = ( c )`, `( c ) CO s && s`, also around a method call or a constructor expression) are accepted. Next to a field, a method call or a bit expression they are expected to be fine | `&&` and string templates |
| [arcanist123/abaplint#8](https://github.com/arcanist123/abaplint/issues/8) | a numeric built-in function compared with such a string expression or with a bit expression (`s && s = strlen( s )`, either side, also in `BETWEEN`) is accepted; with a bit expression `=`, `<>` and `<` are already reported. Against a field and after `WHEN` the function is expected to be valid | `&&` and string templates |
| [arcanist123/abaplint#9](https://github.com/arcanist123/abaplint/issues/9) | a numeric built-in function (`s = s && strlen( s )`, `s &&= strlen( s )`) or an arithmetic or bit expression (`s && i + 1`) as an operand of `&&` is accepted. A numeric field, literal or method call there is expected to be valid | `&&` and string templates |
| [arcanist123/abaplint#10](https://github.com/arcanist123/abaplint/issues/10) | `find( )`, `count( )`, `distance( )`, `line_index( )`, and a length or numeric function of something other than a data object (`c = strlen( s && s )`), compared with a non-numeric operand, are accepted, also with [PR #4741](https://github.com/abaplint/abaplint/pull/4741). Against a numeric operand they are expected to be valid | string functions and functional method calls |
| [arcanist123/abaplint#11](https://github.com/arcanist123/abaplint/issues/11) | an operand after `WHEN` in `SWITCH` that is not constant (a variable, a method call, a function, a calculation) is accepted | `SWITCH` |
| [arcanist123/abaplint#12](https://github.com/arcanist123/abaplint/issues/12) | a bit expression compared with an operand that is not byte-like (`x BIT-AND x = c`) is accepted; with a numeric operand `=`, `<>` and `<` are already reported next to `BIT-AND` | bit expressions |
| [arcanist123/abaplint#13](https://github.com/arcanist123/abaplint/issues/13) | a bit expression used as a number (`i = BIT-NOT x.`, as the argument of a numeric function, as a numeric actual parameter) is accepted. `c` and `string` targets are expected to be valid | bit expressions |
| [arcanist123/abaplint#81](https://github.com/arcanist123/abaplint/issues/81) | in a class, `CASE TYPE OF` without any `WHEN`, or with `DATA` before the first one, is accepted; outside classes only a warning is expected. It builds on the check of [PR #4784](https://github.com/abaplint/abaplint/pull/4784), in 2.120.123 | objects and `CASE TYPE OF` |
| [arcanist123/abaplint#18](https://github.com/arcanist123/abaplint/issues/18) | a constant as offset or length is not checked against the field: beyond it (`c+lc_off`, `c(lc_len)`) and a length of value 0 are accepted, also after [PR #4829](https://github.com/abaplint/abaplint/pull/4829). With a variable offset a constant length beyond the field is expected to be valid. [PR #4759](https://github.com/abaplint/abaplint/pull/4759) also accepts `c+5(ref->lc_len)`, a constant behind `->`, as if it were a variable, which the issue does not cover. The test "ok, offset given by a constant" expects no error. Fixed by [PR #4850](https://github.com/abaplint/abaplint/pull/4850), merged 2026-11-29, for whole numbers without a sign, and the issue is closed (2026-11-29); what is left is arcanist123/abaplint#24 (valid code, see "Now") to #27 | `CONSTANTS`, before a constant is an offset or length |
| [arcanist123/abaplint#19](https://github.com/arcanist123/abaplint/issues/19) | an offset or length on the source of `ASSIGN` to an inline declared field symbol (`ASSIGN c+1(2) TO FIELD-SYMBOL(<fs>).`) is accepted. With a declared field symbol it is expected to be valid | field symbols and `ASSIGN` |
| [arcanist123/abaplint#20](https://github.com/arcanist123/abaplint/issues/20) | `ASSIGN` of a data object with an offset but without a length (`ASSIGN c+2 TO <fs>.`) is accepted. With a length or `*`, and with a source which starts with a field symbol (`<c>+2`), it is expected to be valid | field symbols and `ASSIGN` |

arcanist123/abaplint#18 to #20 change code which [PR #4829](https://github.com/abaplint/abaplint/pull/4829) and
[PR #4830](https://github.com/abaplint/abaplint/pull/4830) changed (`_substring.ts`, `assign.ts`), both in 2.120.123,
so their fixes build on upstream `main`.

## Parked

Nothing in the compiler's scope needs these yet.

- [ ] [PR #4633](https://github.com/abaplint/abaplint/pull/4633) `METHODS` see only the types defined above them
  ([#2556](https://github.com/abaplint/abaplint/issues/2556)), until the compiler compiles classes. A draft since
  2026-11-26, changes requested, closed 2026-11-29 for the open pull request limit, branch `type-before-definition`
  kept on the fork:
  the maintainer sees the cause in the order abaplint reads a class definition (attributes and types first, then
  events, then methods), not in the type lookup that the PR filters. Rework it to read the statements in source order;
  that may also cover the follow-up for `LIKE`, `EVENTS` and `lcl=>ty` on branch `type-before-definition-followups`
  of the fork, to be opened as a PR once #4633 is merged. Out of the patch since it was closed
- [ ] [PR #4635](https://github.com/abaplint/abaplint/pull/4635) a write to a `READ-ONLY` attribute from outside the
  class ([#2097](https://github.com/abaplint/abaplint/issues/2097), also
  [#2611](https://github.com/abaplint/abaplint/issues/2611)), a check for invalid code, until classes are compiled.
  Closed 2026-11-29 for the open pull request limit, branch `read-only-attribute-write` kept on the fork, out of the
  patch. It conflicts with `main` since #4855 (`target.ts`)
- [ ] [PR #4684](https://github.com/abaplint/abaplint/pull/4684) `|` and `}` in `EXEC SQL` or an AMDP body
  ([#4329](https://github.com/abaplint/abaplint/issues/4329)), which abap2go does not compile. Closed 2026-11-29 for
  the open pull request limit, branch `amdp-template-lexer-4329` kept on the fork
- [ ] dataset statements, until file access is compiled, or a package to be built uses the forms of
  [arcanist123/abaplint#54](https://github.com/arcanist123/abaplint/issues/54) or
  [arcanist123/abaplint#55](https://github.com/arcanist123/abaplint/issues/55) (the build checks every object of the
  input packages, so these two refuse a valid program):
  - [arcanist123/abaplint#53](https://github.com/arcanist123/abaplint/issues/53) `DELETE`/`GET`/`SET DATASET` operands
    are not checked; `syntax/statements/transfer.ts` looks for a Target that the `TRANSFER` grammar never produces (not
    raised)
  - [arcanist123/abaplint#54](https://github.com/arcanist123/abaplint/issues/54) `ENDIAN`, `TRUNCATE AT POSITION` and
    `SET DATASET ATTRIBUTES` not parsed
  - [arcanist123/abaplint#55](https://github.com/arcanist123/abaplint/issues/55) inline declarations not handled
- [ ] [arcanist123/abaplint#56](https://github.com/arcanist123/abaplint/issues/56) `INTO` before `WHERE` when `WHERE`
  has an SQL expression (strict mode), until there is database support: only the `strict_sql` rule reports it, and too
  broadly; add to `strictModeChecks` in `5_syntax/expressions/select.ts`
- [ ] [#4690](https://github.com/abaplint/abaplint/issues/4690) rules that report syntax errors: waits for the
  maintainer's answer (see "Rules that replace the syntax check")
- [ ] out of scope since `WRITE` takes strings only (2026-11-27); raised before, open on the fork, not worked on:
  - [arcanist123/abaplint#59](https://github.com/arcanist123/abaplint/issues/59) `sy` components have no type name, so
    `TYPE sy-datum` cannot be told from `TYPE d`. The data elements are expected to be `SYST_<component>` with
    their own output lengths (`SYST_DATUM` 10). Fixed by [PR #4882](https://github.com/abaplint/abaplint/pull/4882),
    in 2.120.137: the name is set if the data element is in the registry
  - [arcanist123/abaplint#80](https://github.com/arcanist123/abaplint/issues/80) `WRITE` with a blank between `/` and a
    number or `(length)` (`WRITE / 5.`, `WRITE / (10) moo.`), expected to be an error: `/`, position and length are one
    word

Closed as raised in error (2026-11-26), kept here so they are not raised again: a number literal of type `i` passed
to a `p` parameter with decimals is valid ([#4751](https://github.com/abaplint/abaplint/issues/4751)); an unsupported
HTML tag in ABAP Doc is expected to give warnings only ([#4655](https://github.com/abaplint/abaplint/issues/4655)).

## In the patch

The patch is replaced by a package since 2026-12-22 (see "The package"). What follows is its record.

Released and out of the patch:
- by 2.120.151: [#5191](https://github.com/abaplint/abaplint/pull/5191) to
  [#5197](https://github.com/abaplint/abaplint/pull/5197), [#5199](https://github.com/abaplint/abaplint/pull/5199) to
  [#5208](https://github.com/abaplint/abaplint/pull/5208), [#5213](https://github.com/abaplint/abaplint/pull/5213) to
  [#5215](https://github.com/abaplint/abaplint/pull/5215), [#5217](https://github.com/abaplint/abaplint/pull/5217) to
  [#5219](https://github.com/abaplint/abaplint/pull/5219), [#5222](https://github.com/abaplint/abaplint/pull/5222) to
  [#5225](https://github.com/abaplint/abaplint/pull/5225), [#5230](https://github.com/abaplint/abaplint/pull/5230),
  [#5231](https://github.com/abaplint/abaplint/pull/5231), [#5233](https://github.com/abaplint/abaplint/pull/5233) and
  [#5235](https://github.com/abaplint/abaplint/pull/5235); 2.120.149 was pinned on 2026-12-19 with #5191 to #5217 in
  the patch
- by 2.120.147: [#5132](https://github.com/abaplint/abaplint/pull/5132) (`USING KEY` with `FROM` and `TO` in
  `DELETE itab`, and in front of `FROM` in `MODIFY itab`), [#5133](https://github.com/abaplint/abaplint/pull/5133)
  (`LOOP … WHERE` and `READ TABLE … INDEX` by a sorted secondary key),
  [#5134](https://github.com/abaplint/abaplint/pull/5134) (the alias of a secondary key),
  [#5138](https://github.com/abaplint/abaplint/pull/5138) (numeric functions on the right of the string and byte
  operators), [#5139](https://github.com/abaplint/abaplint/pull/5139) (`LOOP AT GROUP` with `TRANSPORTING NO
  FIELDS`), [#5140](https://github.com/abaplint/abaplint/pull/5140) (`STEP` and `USING KEY` behind `INDEX INTO` in
  `FOR … IN itab`), [#5141](https://github.com/abaplint/abaplint/pull/5141) (`STEP` and `USING KEY` in
  `VALUE ( LINES OF itab )`), [#5142](https://github.com/abaplint/abaplint/pull/5142) (the table range in
  `REPLACE … IN TABLE itab`) and [#5143](https://github.com/abaplint/abaplint/pull/5143) (the initial size of a
  dictionary table type from `OCCURS`). Also PRs that were never in the patch:
  [#5147](https://github.com/abaplint/abaplint/pull/5147) (a calculation as the key of `GROUP BY` has its
  calculation type, arcanist123/abaplint#141), [#5150](https://github.com/abaplint/abaplint/pull/5150),
  [#5153](https://github.com/abaplint/abaplint/pull/5153) and [#5156](https://github.com/abaplint/abaplint/pull/5156)
  (the additions, the mandatory `GROUP BY` and the names of `FOR GROUPS`),
  [#5154](https://github.com/abaplint/abaplint/pull/5154) (`GROUP SIZE` and `GROUP INDEX` need a group) and
  [#5158](https://github.com/abaplint/abaplint/pull/5158) (literals for parameters of the generic type `p`,
  arcanist123/abaplint#70)
- by 2.120.146: [#5093](https://github.com/abaplint/abaplint/pull/5093) (`APPEND` and `INSERT LINES OF` with
  `STEP` and `USING KEY`), [#5095](https://github.com/abaplint/abaplint/pull/5095) (`INSERT … INDEX` converts a
  character-like work area to a numeric row), [#5096](https://github.com/abaplint/abaplint/pull/5096) and
  [#5097](https://github.com/abaplint/abaplint/pull/5097) (`COMPARING` and `TRANSPORTING` of `READ TABLE`),
  [#5098](https://github.com/abaplint/abaplint/pull/5098) (`INITIAL SIZE` from `OCCURS n`),
  [#5099](https://github.com/abaplint/abaplint/pull/5099) (`BIT-NOT` repeated before an operand),
  [#5100](https://github.com/abaplint/abaplint/pull/5100) (parentheses around a single operand after `CASE` or
  `WHEN`), [#5102](https://github.com/abaplint/abaplint/pull/5102) (`DELETE itab` with `STEP`),
  [#5106](https://github.com/abaplint/abaplint/pull/5106) (`ELSE UNASSIGN` after `ASSIGNING`, `REFERENCE INTO`
  in `COLLECT` and `MODIFY`), [#5111](https://github.com/abaplint/abaplint/pull/5111) (`TABLE KEY keyname` in a
  table expression, before that arcanist123/abaplint#126), [#5115](https://github.com/abaplint/abaplint/pull/5115)
  (`SET BIT` and `GET BIT` of parameters of type `data` and `simple`),
  [#5116](https://github.com/abaplint/abaplint/pull/5116) (`RANGE` of `ADD … THEN … UNTIL` and
  `WHILE … VARY`) and [#5119](https://github.com/abaplint/abaplint/pull/5119) (`DEFAULT` in `REF`). Also checks that
  were never in the patch: [#5114](https://github.com/abaplint/abaplint/pull/5114) (expressions after `WHEN`),
  [#5122](https://github.com/abaplint/abaplint/pull/5122) and [#5123](https://github.com/abaplint/abaplint/pull/5123)
  (operands of the string and byte operators), [#5124](https://github.com/abaplint/abaplint/pull/5124) (static bounds
  of `n`, `d` and `t`) and [#5125](https://github.com/abaplint/abaplint/pull/5125) (parentheses in the argument of a
  numeric function in a comparison). With them the layer 2 checks of static bounds (`src/check/substring.ts`) and of
  parentheses in an argument (`src/check/comparison.ts`) are gone, and `src/check/case.ts` has only `boolx( )` and
  `bit-set( )` after `WHEN` left
- by 2.120.143: [#5051](https://github.com/abaplint/abaplint/pull/5051) (the alias of the primary key in
  `LOOP … USING KEY`), [#5052](https://github.com/abaplint/abaplint/pull/5052) (`INITIAL SIZE` of table types),
  [#5053](https://github.com/abaplint/abaplint/pull/5053) and [#5057](https://github.com/abaplint/abaplint/pull/5057)
  (moves and comparisons of structures), [#5072](https://github.com/abaplint/abaplint/pull/5072) (the groups of a
  dictionary structure included in another, arcanist123/abaplint#118)
- by 2.120.141: [#5018](https://github.com/abaplint/abaplint/pull/5018) (`DATA(var)` and `FINAL(var)` as subfields,
  arcanist123/abaplint#110) and [#5019](https://github.com/abaplint/abaplint/pull/5019) (the type of a text literal
  with doubled quotes or parts joined with `&`, arcanist123/abaplint#113)
- in 2.120.138: #4996 (`OVERLAY`), #5002 (`FIND … MATCH LENGTH` after `SECTION LENGTH`) and #5005 (`REPLACE` inline
  declarations, arcanist123/abaplint#107), and [#5007](https://github.com/abaplint/abaplint/pull/5007) of another
  author (a string template after `WHEN`, reported before the layer 2 check of `src/check/case.ts`)
- in 2.120.137: #4882 (`sy` components typed with data elements), #4967 and #4968 (inline declarations), #4970 and
  #4978 (dictionary types, arcanist123/abaplint#101), #4984, #4986, #4991 and #4992
- in 2.120.128: #4874, #4892, #4895, #4896, #4897, #4900, #4903 and #4908
- in 2.120.127: #4879 and #4880, and [#4653](https://github.com/abaplint/abaplint/pull/4653) of another author
  (`CONTINUE` outside a loop, its layer 2 check is gone)
- in 2.120.126: #4631, #4741 (its layer 2 check is gone since 2026-11-29), #4849 to #4851, #4853, #4854, #4857,
  #4862, #4863, #4865 and #4875
- in 2.120.125: [PR #4739](https://github.com/abaplint/abaplint/pull/4739) (`RETRY` outside a `CATCH` block,
  [#4723](https://github.com/abaplint/abaplint/issues/4723)), [PR #4844](https://github.com/abaplint/abaplint/pull/4844)
  (`COMPUTE` checked as an assignment)
- in 2.120.123: [PR #4784](https://github.com/abaplint/abaplint/pull/4784) (in a class, `CASE` without `WHEN`,
  [#4744](https://github.com/abaplint/abaplint/issues/4744)), [PR #4811](https://github.com/abaplint/abaplint/pull/4811)
  (a calculation before `IS [NOT] INITIAL`, [#4802](https://github.com/abaplint/abaplint/issues/4802)),
  [PR #4828](https://github.com/abaplint/abaplint/pull/4828) (a `utclong` in a calculation or with an offset or length,
  [#4745](https://github.com/abaplint/abaplint/issues/4745), part of
  [#4729](https://github.com/abaplint/abaplint/issues/4729)), [PR #4829](https://github.com/abaplint/abaplint/pull/4829)
  (a substring length of 0, [#4730](https://github.com/abaplint/abaplint/issues/4730)),
  [PR #4830](https://github.com/abaplint/abaplint/pull/4830) (an offset or length taking a whole numeric field,
  arcanist123/abaplint#15), [PR #4832](https://github.com/abaplint/abaplint/pull/4832) (a dictionary type of data type
  `UTCL` is a `utclong`, arcanist123/abaplint#16), [PR #4836](https://github.com/abaplint/abaplint/pull/4836) (the
  character-like initial part of a flat structure)
- in 2.120.122: [PR #4766](https://github.com/abaplint/abaplint/pull/4766) (`bit-set( )` and `boolx( )` parse,
  [#4764](https://github.com/abaplint/abaplint/issues/4764)), [PR #4767](https://github.com/abaplint/abaplint/pull/4767)
  (a named argument of `abs( )`, [#4750](https://github.com/abaplint/abaplint/issues/4750)),
  [PR #4768](https://github.com/abaplint/abaplint/pull/4768) (parentheses in built-in arguments, part of
  [arcanist123/abaplint#65](https://github.com/arcanist123/abaplint/issues/65)),
  [PR #4773](https://github.com/abaplint/abaplint/pull/4773) (`sep` of `from_mixed( )`,
  [#4769](https://github.com/abaplint/abaplint/issues/4769)), [PR #4774](https://github.com/abaplint/abaplint/pull/4774)
  (parentheses around operands, [#4771](https://github.com/abaplint/abaplint/issues/4771))
- in 2.120.121: [PR #4716](https://github.com/abaplint/abaplint/pull/4716) (`NOT NOT`,
  [#4714](https://github.com/abaplint/abaplint/issues/4714)), [PR #4727](https://github.com/abaplint/abaplint/pull/4727)
  (`d` against a result of type `i`, [#4726](https://github.com/abaplint/abaplint/issues/4726)),
  [PR #4737](https://github.com/abaplint/abaplint/pull/4737) (number literals beyond `i`,
  [#4736](https://github.com/abaplint/abaplint/issues/4736)), [PR #4740](https://github.com/abaplint/abaplint/pull/4740)
  (`CATCH` of a non-exception, [#4725](https://github.com/abaplint/abaplint/issues/4725)),
  [PR #4758](https://github.com/abaplint/abaplint/pull/4758) (`SPLIT ... IN BYTE MODE`,
  [#4757](https://github.com/abaplint/abaplint/issues/4757)), [PR #4759](https://github.com/abaplint/abaplint/pull/4759)
  (substring bounds with a variable, [#4742](https://github.com/abaplint/abaplint/issues/4742))
- in 2.120.119: `WRITE` of a utclong ([#4700](https://github.com/abaplint/abaplint/issues/4700),
  [PR #4701](https://github.com/abaplint/abaplint/pull/4701)), which the compiler now compiles

## Backlog

Not run into by abap2go. All 380 open issues were read on 2026-11-23, and the parser / check_syntax ones run through
abaplint (main `af7440a`, default config, `v757`).

### Valid ABAP mistreated

- [x] [arcanist123/abaplint#96](https://github.com/arcanist123/abaplint/issues/96) `val8` and `val9` of `cmax( )` and
  `cmin( )`, `max` of `distance( )` and a constructor expression with a non-character result as an argument of
  `cmax( )` and `cmin( )` are reported.
  [PR #4908](https://github.com/abaplint/abaplint/pull/4908), in 2.120.128
- [x] [arcanist123/abaplint#95](https://github.com/arcanist123/abaplint/issues/95) `case` of `to_mixed( )` and
  `from_mixed( )` that is not a `c` of length 1 is reported as not compatible.
  [PR #4991](https://github.com/abaplint/abaplint/pull/4991), in 2.120.137
- [x] [arcanist123/abaplint#97](https://github.com/arcanist123/abaplint/issues/97) `minutes` of `utclong_add( )` of
  type `i`, `int1`, `int2` or `x` is reported.
  [PR #4992](https://github.com/abaplint/abaplint/pull/4992), in 2.120.137
- [x] [arcanist123/abaplint#93](https://github.com/arcanist123/abaplint/issues/93) `u(8)` and `u+0(8)` of a `utclong`,
  the whole field, are reported as a substring the type does not permit.
  [PR #4903](https://github.com/abaplint/abaplint/pull/4903), in 2.120.128
- [ ] **[#1809](https://github.com/abaplint/abaplint/issues/1809)** a macro of the same name in two methods: the
  second call expands the first definition, `"foo" not found`; macros need scoping by position (keyword
  documentation: a macro is valid from its DEFINE onward). Valid code is expanded wrongly
- [x] [#4757](https://github.com/abaplint/abaplint/issues/4757) `SPLIT ... IN BYTE MODE`: byte-like targets are
  rejected and inline targets are typed `string` instead of `xstring` (character targets are accepted, though an error
  is expected). Fixed by [PR #4758](https://github.com/abaplint/abaplint/pull/4758), in 2.120.121
- [x] [#4769](https://github.com/abaplint/abaplint/issues/4769) `from_mixed( val = s sep = c )` with a variable of type
  `c` was reported as not compatible, `sep` being typed as an integer, while `sep = 1` and `sep = i`, where an error is
  expected, were accepted. Found 2026-11-26 while fixing arcanist123/abaplint#65. Fixed by
  [PR #4773](https://github.com/abaplint/abaplint/pull/4773), in 2.120.122
- [x] [#4764](https://github.com/abaplint/abaplint/issues/4764) `bit-set( 1 )` and `boolx( bool = i = 1 )` do not
  parse: `bit-set` is lexed as `bit`, `-`, `set`, and the logical expression of `boolx( )` is not handled the way
  `boolc( )` and `xsdbool( )` are in `Source`. Found 2026-11-26 while fixing arcanist123/abaplint#71; valid code that
  fails to parse. Fixed by [PR #4766](https://github.com/abaplint/abaplint/pull/4766), in 2.120.122: both are their own
  forms in `Source`, typed `xstring`. `boolx( bool = abap_true )`, no logical expression, still parses as a method call
- [ ] [arcanist123/abaplint#15](https://github.com/arcanist123/abaplint/issues/15) an access which takes a whole
  numeric field, with the offset `0`, the length `*` or the field's length in bytes (`i+0`, `i(*)`, `i+0(4)`, `f(8)`,
  `p+0(5)`), is reported as a substring the type does not permit, while ABAP is expected to accept it; only `p(5)` is
  accepted. Found 2026-11-27 while fixing #4745. Fixed in [PR #4830](https://github.com/abaplint/abaplint/pull/4830),
  in 2.120.123. On the generic type `decfloat` only the offset `0` and the length `*`
  are accepted. Not covered: a constant as the offset or length. The issue is closed (2026-11-29)
  - [x] follow-up once [PR #4631](https://github.com/abaplint/abaplint/pull/4631) is merged: the byte length of an integer comes from `IntegerType.getBytes()`,
    [PR #4865](https://github.com/abaplint/abaplint/pull/4865), merged 2026-11-29

### Invalid ABAP accepted

No error from check_syntax where ABAP is expected to give one:
- [ ] the lossless calculation (found 2026-12-08, layer 2 check `src/check/exact.ts`): `EXACT type( arith_exp )` and
  `COMPUTE EXACT` with `**`, `DIV`, `MOD`, a function other than `abs`, `sign`, `ceil`, `floor`, `trunc`, `frac`,
  `round`, `rescale`, `nmax` and `nmin`, a constructor expression, an operand of type `f`, `x` or `xstring`, or the type `f`
  (keyword documentation, "arith_exp - Lossless Calculations"); and `COMPUTE` with an inline declaration
- [ ] [arcanist123/abaplint#96](https://github.com/arcanist123/abaplint/issues/96) operands of the wrong kind of the
  length functions, `cmax( )`, `cmin( )` and `distance( )`
- [ ] [arcanist123/abaplint#95](https://github.com/arcanist123/abaplint/issues/95) operands of the case functions that
  are not character-like, and `TRANSLATE … CASE` of a field that is not
- [x] [arcanist123/abaplint#93](https://github.com/arcanist123/abaplint/issues/93) a `utclong` as offset or length of a
  substring. [PR #4903](https://github.com/abaplint/abaplint/pull/4903), in 2.120.128
- [ ] [arcanist123/abaplint#94](https://github.com/arcanist123/abaplint/issues/94) an inline declaration from a
  substring of a flat field whose length is not static
- [ ] **[#2088](https://github.com/abaplint/abaplint/issues/2088)** rest: assignment to an IMPORTING (by reference)
  parameter or a constant is reported; `SORT itab`, `APPEND ... TO itab` and `CLEAR text` on IMPORTING parameters
  are not. Overlaps [#2097](https://github.com/abaplint/abaplint/issues/2097) /
  [PR #4635](https://github.com/abaplint/abaplint/pull/4635) (write positions, closed 2026-11-29); do it together with
  [PR #4635](https://github.com/abaplint/abaplint/pull/4635)
- [ ] [arcanist123/abaplint#72](https://github.com/arcanist123/abaplint/issues/72) `bit` of `boolx( )` takes a
  calculation, parentheses, a built-in function, a constructor or a table expression, while ABAP is expected to allow
  only a data object. Found 2026-11-26 while fixing arcanist123/abaplint#65
- [ ] [arcanist123/abaplint#66](https://github.com/arcanist123/abaplint/issues/66) APPEND (and other index operations)
  to a generic `ANY TABLE` is expected to be an error, abaplint only checks hashed; the test "ok, APPEND TO generic
  tables" still expected no error for `ct_any`. `APPEND` is reported by 2.120.147, `INSERT … INDEX` is not
- [ ] **[#1692](https://github.com/abaplint/abaplint/issues/1692)** PRIVATE SECTION of a global class uses a class
  from `locals_imp`: no error (only the PUBLIC SECTION check exists, "is local to the class pool")
- [ ] [#895](https://github.com/abaplint/abaplint/issues/895) `CLASS lcl DEFINITION DEFERRED.` and the class never
  defined
- [ ] [#3398](https://github.com/abaplint/abaplint/issues/3398) REPORT statement in an include program (SUBC I) that
  is included in a report
- [ ] [#3611](https://github.com/abaplint/abaplint/issues/3611) rest: TYPES names over 30 characters (BEGIN OF name,
  table type) not reported; field names and DATA names are
- [ ] [#3041](https://github.com/abaplint/abaplint/issues/3041) `APPEND INITIAL LINE TO sorted_tab`: the docs suggest
  a runtime check (ITAB_ILLEGAL_SORT_ORDER); work out the expected behaviour before any PR, ask to close if runtime
  only
- [ ] found in the second inventory of the refusals of milestone 2 (2026-12-22), compiled by abap2go as abaplint takes
  them: a comparison of internal tables whose deep line types are not comparable ([arcanist123/abaplint#244](https://github.com/arcanist123/abaplint/issues/244); the Go does not build);
  `INSERT LINES OF … FROM` with a secondary hash key ([arcanist123/abaplint#245](https://github.com/arcanist123/abaplint/issues/245)); `MODIFY … INDEX … USING KEY` without `TRANSPORTING`,
  which overwrites the sorted secondary key ([arcanist123/abaplint#246](https://github.com/arcanist123/abaplint/issues/246)); `LOOP AT … STEP n WHERE` with `n` other than 1 or -1
  ([arcanist123/abaplint#247](https://github.com/arcanist123/abaplint/issues/247)); `DESCRIBE FIELD itab[ … ]` ([arcanist123/abaplint#248](https://github.com/arcanist123/abaplint/issues/248)); a table expression as the target of `SPLIT … INTO`,
  `REPLACE … IN`, `TRANSLATE` and `SHIFT` ([arcanist123/abaplint#249](https://github.com/arcanist123/abaplint/issues/249); `MOVE … TO` is #216); `CORRESPONDING … FROM lookup_tab USING`
  with a standard table and no sorted or hash key ([arcanist123/abaplint#250](https://github.com/arcanist123/abaplint/issues/250))
- [x] [arcanist123/abaplint#16](https://github.com/arcanist123/abaplint/issues/16) a dictionary type of data type
  `UTCL` was read as `c LENGTH 27` (`ddic.ts`) instead of `utclong`. Fixed by
  [PR #4832](https://github.com/abaplint/abaplint/pull/4832), in 2.120.123
- [x] [arcanist123/abaplint#17](https://github.com/arcanist123/abaplint/issues/17) in a calculation, the operand after
  a constructor expression (`CONV`, `COND`, `SWITCH`, `VALUE`, `EXACT`, `REDUCE`) is not checked as an operand of it: a
  reference or a `utclong` there is accepted, and after `SWITCH`, `VALUE` and `EXACT` an unknown field too. The type is
  wrong for valid code (`DATA(x) = CONV i( 1 ) + p.` gives `i`, expected `p`), which the compiler takes over. Found
  2026-11-27 while fixing #4729. Fixed by [PR #4854](https://github.com/abaplint/abaplint/pull/4854), merged 2026-11-29,
  in
  2.120.126; after `EXACT` by [PR #4896](https://github.com/abaplint/abaplint/pull/4896), in 2.120.128

Expected behaviour not worked out yet: [#3398](https://github.com/abaplint/abaplint/issues/3398),
[#1692](https://github.com/abaplint/abaplint/issues/1692). Dropped:
[#3414](https://github.com/abaplint/abaplint/issues/3414) is an ABAP Cloud issue ("Class ... not found/released"),
and ABAP Cloud is not the reference.

Already fixed on `main`, commented 2026-11-23 for the reporter or the maintainer to close. Left to do: comment on
[#4190](https://github.com/abaplint/abaplint/issues/4190) once it is clear what
[PR #4459](https://github.com/abaplint/abaplint/pull/4459) adds; [#3589](https://github.com/abaplint/abaplint/issues/3589)
(screenshot only) not commented.

Diagnostics only (no effect on what is accepted):
- [ ] [#2267](https://github.com/abaplint/abaplint/issues/2267) a statement that does not parse inside a method gives
  "Expected ENDMETHOD" at the start of the class, far from the real error; the maintainer points to the structure
  rewrite [#1975](https://github.com/abaplint/abaplint/issues/1975), so probably large

### Rules that replace the syntax check

Found 2026-11-23. Some findings that ABAP gives as syntax errors come from rules, not from check_syntax: they can be
switched off, and code that uses SyntaxLogic directly (e.g. downport) does not see them. Such checks belong in
check_syntax. abap2go already turns on unknown_types, implement_methods and begin_end_names next to check_syntax
(`src/validation.ts`), so for those three the gain is consistency. Inventory done: on a snippet for each,
check_syntax alone reports nothing and the rule reports it. ABAP is expected to give an error for:
- unknown_types: unknown type (respects errorNamespace, keep that when moving)
- implement_methods: method or interface method not implemented; ABSTRACT method in a non-abstract class
- method_implemented_twice: METHOD twice; method declared twice
- superclass_final: INHERITING FROM a FINAL class
- begin_end_names: END OF name differs from BEGIN OF; TYPES BEGIN OF without components
- identical_form_names: two FORMs with the same name
- check_include: INCLUDE that does not exist (without IF FOUND)

Not syntax errors, dropped: mix_returning (a Clean ABAP style rule), unhandled_classic_exception (a runtime
error). Not part of the source syntax check, dropped: global_class, cloud_types, local_testclass_consistency.
Since 2026-11-27 (see "Two layers") abap2go simply turns these rules on next to check_syntax in
`src/validation.ts`, as it does for the first three; whether they move into check_syntax is the maintainer's choice.
- [ ] turn on method_implemented_twice, superclass_final, identical_form_names and check_include in
  `src/validation.ts`
- [ ] optional, only if [#4690](https://github.com/abaplint/abaplint/issues/4690) is answered with a yes: start with
  one small, clear case as a PR. Suggested first: identical_form_names or superclass_final (small, self-contained)
- note: our own PRs [#4633](https://github.com/abaplint/abaplint/pull/4633) (closed 2026-11-29, parked) and
  [#4636](https://github.com/abaplint/abaplint/pull/4636) (merged) report through unknown_types; once the approach is
  agreed, they move too

### Non-Unicode-only syntax

Found 2026-11-22. abaplint has no notion of non-Unicode programs: no config setting, the UCCHECK flag of the program
is not read. The grammar accepts old and modern forms together, while the syntax check assumes Unicode (e.g. byte
lengths in `_check_database_work_area.ts`). In modern ABAP every program is Unicode, so non-Unicode-only forms are
expected to be syntax errors; abaplint accepts several of them, for every `syntax.version`. Following ABAP, this
belongs in the parser / check_syntax, not in a rule option.

Asked 2026-11-26 in
[a comment on #4753](https://github.com/abaplint/abaplint/issues/4753#issuecomment-7196231659): either non-Unicode-only
forms are errors everywhere, or the Unicode flag of the program (UCCHECK) or a config setting decides, with Unicode as
the default.

**Since 2026-11-27 this is layer 2** (see "Two layers"). abaplint accepts some of these forms on purpose:
`OPEN DATASET f.` with no addition parses since [PR #3571](https://github.com/abaplint/abaplint/pull/3571).
Non-Unicode programs are out of scope for abap2go. It reads the UCCHECK flag of each program itself: its scope pass refuses a
program without the flag, and its layer 2 checks reject the non-Unicode-only forms in the others. #4753 no longer
blocks anything. The inventory below is the list of those checks. Each form is a missing addition, visible in the
tree, or a rule on types, so the checks do not depend on how abaplint resolves ambiguous parses
([abaplint_ambiguous_parsing.md](abaplint_ambiguous_parsing.md), "Unicode flag").

Checked in layer 2 (2026-11-28; the rules are those of the ABAP keyword documentation for Unicode programs):
- [x] missing additions (`src/check/additions.ts`): `OPEN DATASET` without `FOR ...` or `IN ... MODE`
  ([#4753](https://github.com/abaplint/abaplint/issues/4753); with no addition at all it parses since
  [66bfba641](https://github.com/abaplint/abaplint/commit/66bfba641)) and `IN TEXT MODE` without `ENCODING`;
  `DESCRIBE FIELD ... LENGTH` and `DESCRIBE DISTANCE` without `IN ... MODE`
- [x] operands that are not character-like, or in byte mode not byte-like (`src/check/string_operands.ts`):
  `CONDENSE`, `TRANSLATE`, `SPLIT`, `CONCATENATE`, `OVERLAY`, `SHIFT`, `SEARCH`, `FIND`, `REPLACE ... IN BYTE
  MODE`, `CLEAR ... WITH` (its value also of length 1), `SET BIT`, `GET BIT`; no `string` either for the target of
  `UNPACK` and the field of `DESCRIBE FIELD ... LENGTH ... IN CHARACTER MODE`. A structure is character-like if
  it is flat and has components of type `c`, `n`, `d` and `t` only, and never byte-like
- [x] an offset or length on a structure (`src/check/structure_offset.ts`): only on a flat structure, within its
  character-like initial part; without a length, or with `(*)`, only if it is character-like throughout
- already errors in abaplint: `CONCATENATE` of byte-like fields without `IN BYTE MODE`, `REPLACE` in character mode
  and `TRANSLATE ... CODE PAGE` (does not parse), and part of the rules above, whose cases stop layer 2 for the object

Found and left for later (invalid code that is accepted; the issues are described under "Later"):
- [ ] a move or comparison between a structure and a field, or between two structures, whose fragment views do not
  match ([arcanist123/abaplint#32](https://github.com/arcanist123/abaplint/issues/32),
  [arcanist123/abaplint#52](https://github.com/arcanist123/abaplint/issues/52)). With the structure rules of the
  conversion table; the compiler compiles no structure yet
- [ ] a structure as an operand of `&&`
  ([arcanist123/abaplint#33](https://github.com/arcanist123/abaplint/issues/33)), and `DO ... VARYING` and
  `WHILE ... VARY` without a `RANGE` that is needed
  ([arcanist123/abaplint#34](https://github.com/arcanist123/abaplint/issues/34))
- [ ] with the string, byte and bit operators (milestone step 8): their operand types
  ([arcanist123/abaplint#82](https://github.com/arcanist123/abaplint/issues/82),
  [arcanist123/abaplint#83](https://github.com/arcanist123/abaplint/issues/83), fork #4 to #6) and `BIT-NOT` of an
  operand that is not byte-like ([arcanist123/abaplint#35](https://github.com/arcanist123/abaplint/issues/35))
- [ ] with the built-in functions (milestone step 9): `xstrlen( )` of a field that is not byte-like (also #35)
- [ ] rest of the inventory, not gone through yet: parameter passing, `EXPORT` and `IMPORT`, the database and file
  statements other than `OPEN DATASET`, table statements with structures, `ASSIGN ... CASTING` and Open SQL work
  areas

The inventory also found valid code that abaplint rejects, a layer 1 matter (see "Valid code that abaplint
rejects"): [arcanist123/abaplint#28](https://github.com/arcanist123/abaplint/issues/28) to
[#31](https://github.com/arcanist123/abaplint/issues/31) (see "Later"), and
`OPEN DATASET ... IN LEGACY BINARY MODE BIG ENDIAN`, which does not parse
([arcanist123/abaplint#54](https://github.com/arcanist123/abaplint/issues/54)).
