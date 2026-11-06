# Chapter 4 — Diagnostics & Failure Triage

## Core Idea

Every PML Unit failure is the same object: an **error 196 at column 1**, whose text is the assertion message, whose call stack points back to the failing line. The runner serialises exactly four things out of that error — `!!error.text`, `!!error.line`, `!!error.command`, `!!error.callstack` — and the window renders them. So triage is mechanical: read the message, read the top stack frame, decide whether the message is the whole story, and if it is not, fix the *test* before fixing the code.

## Frameworks Introduced

### The failure payload

`PmlAssert.fail` raises through `!!messageFile.error(196, 1, !message)`. The runner's marshaller turns that into an `ARRAY`:

| Slot | Value | Where you see it |
|---|---|---|
| 1 | `!!error.text` — your assertion message | headline of the failure detail |
| 2 | `!!error.line` | the reported line |
| 3 | `!!error.command` | the source line that raised |
| 4..n | `!!error.callstack` — flattened frames | the trace list |

The C# side parses slots 1..n into `PmlError`: first string is the message, then pairs of (line information, call site). Line information is expected to match:

```
^ *(?:In|Called from) line (\d+) of (.+)$
```

and the call site string carries a `^^` marker at the failing column, which the view renders as a caret under the source text. That is why the detail pane shows:

```
(196,1) Equality check failed.
In line 12 of D:\myproject\pmllib-tests\vesseldataTest.pmlobj
!assert.equal(!quantity.string(!fmt), '12.50', 'two decimal places, no rounding drift')
                                     ^^
```

If `!!error.callstack` is empty, the C# side synthesises placeholder frames (`*** Error Line not available`), which is what you see for errors raised outside compiled PML (e.g. from a .NET callback).

### Error codes you will actually meet

| Code | Meaning | Typical source in a test |
|---|---|---|
| `(196,1)` | assertion failed | `PmlAssert.fail` |
| `(2,779)` | method not found / no such member | `.equal(0, '0')`, misspelled method on a UDO |
| `(61,2)` | command not recognised | a PML 1 construct or invented keyword in the file |
| `(196,n)` other | other raised errors from production code | whatever the code under test raises |
| `(1000,0)` | assembly/addin already loaded | marapi `import` re-run |

Distinguishing `(196,1)` from the rest is the first triage question: **is this my assertion talking, or is the code under test raising something the assertion never reached?**

### Reading a red test, in order

1. **Is the message one you wrote?** If yes, the assertion fired and the failure is a genuine expectation mismatch. Go to step 3.
2. **Is the message `Equality check failed.` / `Less than check failed.`?** Then you passed no message. The *next* step is to add one — because right now you are about to add `$P` statements to find the actual value, which is strictly worse. Re-run with `!assert.equal(!actual, !expected, 'actual=' & !actual.string() & ' expected=' & !expected.string())`.
3. **Is the code `(2,779)`?** The comparison crossed types. That is a finding about the code under test (it returned `STRING` where you expected `REAL`, or you called a method that does not exist). Do not coerce in the test to make it green; decide which side is wrong and assert accordingly.
4. **Is the frame at a line that is not in your test file?** The raise came from production code called by the test. Read the production line, not the test line.
5. **Is the frame at the `handle` line of a trap?** Then `elsehandle NONE` fired in the wrong branch or the trap is swallowing something. Re-read the trap shape — the risky call must be the statement *before* `handle`.

### The five failure messages that mean the test is wrong, not the code

| Symptom in the failure pane | Real cause |
|---|---|
| `Method <REAL>.STRING(...) not found` | `!assert.equal(!n.string(), ...)` on an unset REAL, or wrong overload |
| `Equality check failed.` with no values | no message passed |
| failure at `object XxxTest()` constructor line | a `member` used by `setup` was never declared in `define object` |
| failure at `.setup()` line | `setup` raised (bad fixture path, missing file), so the test never ran |
| test absent entirely, suite green | discovery drop — [ch01](ch01-discovery-and-lifecycle.md), not this chapter |

### The gate's own codes

`tools/test-pml-tests.ps1` reports the static half of triage before you ever launch the product:

| Code | Severity | Meaning |
|---|---|---|
| E001 | error | test-case name violates `^[a-z][a-z0-9]*$` |
| E002 | error | not exactly one `define object`, or name ≠ file name |
| E003 | error | `.test*` parameter count ≠ 1, or type ≠ `PmlAssert` |
| E004 | error | `.setup`/`.tearDown` has parameters |
| E005 | error | test name has punctuation (throws past discovery; can break the whole load) |
| E006 | error | `pml.index` lists a file that is not there |
| E007 | error | tree-sitter found ERROR nodes (`-Parse`) |
| E008 | error | `member .x is ANY` / `!x is ANY` — ANY is signature-position only |
| E009 | error | `pml.index` has no `/dir/` line at all — every entry is discarded |
| E010 | error | index entry before the first `/dir/` line |
| E011 | error | suite root not reachable from `PMLLIB` (opt-in `-EnvCheck`) |
| E012 | error | comment line in `pml.index` — read as a file name |
| W001 | warn | `*test.pmlobj` with no `.test*` method |
| W002 | warn | parameter without `is <TYPE>` |
| W003 | warn | test file not reachable from the given index |
| W004 | warn | duplicate test method name |
| W005 | warn | `null` used as a token |
| W006 | warn | single-bang read of a built-in global (`!ce` for `!!ce`) |
| W007 | warn | inline `--` comment after a statement |
| W008 | warn | two files declare the same object name |
| I002 | info | file name is not lowercase (only bites on case-sensitive hosts) |
| I003 | info | syntax gate missing, `-Parse` skipped |

E-codes mean the runner will disagree with you about what exists. W-codes mean it will run but the result may be misleading.

## Key Concepts

- **One payload shape**: text, line, command, call stack — nothing else survives the boundary.
- **`(196,1)` is the assertion; anything else is the code under test.**
- **Stack frame text** is `In|Called from line N of <file>` plus a `^^` column marker.
- **A missing frame** means the raise came from outside compiled PML.

## Mental Models

- **The failure pane is a serialisation of four fields.** If the information you need is not in one of them, it does not exist at run time — capture it into the message instead.
- **Assertion messages are logs that only fire on failure.** Treat writing them as writing the log line you will need, for free, with zero noise on green runs.
- **Diagnose in the cheapest order**: gate (offline, seconds) → discovery (is the test listed?) → message quality → actual assertion.

## Anti-patterns

- **Debug-by-`$P`.** Printing in a test to discover values, instead of putting them in the message. The `$P` output interleaves with the runner's own console and is gone once the window scrolls.
- **`handle ANY` around an assertion.** Swallows `(196,1)`; the test goes green asserting nothing.
- **Treating `(2,779)` as flakiness.** It is deterministic — a type or name mismatch.
- **Widening a trap to `handle ANY` to "fix" a red.** It hides the code that raised and leaves a test that cannot fail.
- **Reading only the headline and not the frame.** The top frame tells you *which* assertion; the message alone often does not, when you reused one string.
- **Assuming an empty `.callstack` means no failure.** The marshaller still returns slot 1; check `!errors.empty()`, not `!errors[4]`.

## Code Examples

**Make the failure self-describing** (the single highest-value habit):

```pml
-- WEAK: on failure you learn nothing
!assert.equal(!volume.string(!fmt), '3.1416')

-- STRONG: on failure you learn everything you need.
-- PML statements do not continue across lines, so the message is built with
-- & on one line -- that one-line constraint is why messages stay terse.
!assert.equal(!volume.string(!fmt), '3.1416', 'formatted volume for d=2 h=1 should be 3.1416 but was ' & !volume.string(!fmt))
```

Note the deliberate duplication of the actual value: if `!volume` is unset, the message-building itself raises `(2,779)`, which still points at the right line.

**Harvest the failure the way the runner does**, for a headless run:

```pml
define function !!reportTestFailure(!errors is ARRAY) is STRING
    if (!errors.empty()) then
        return 'PASSED'
    endif
    !report = 'FAILED: ' & !errors[1].string()
    if (!errors.size() geq 2) then
        !report = !report & ' (line ' & !errors[2].string() & ')'
    endif
    if (!errors.size() geq 4) then
        -- whatever the call stack holds, at least summarise its size
        !report = !report & ' [' & !errors.size().string() & ' payload entries]'
    endif
    return !report
endfunction
```

**Narrow the trap so the code stays meaningful**:

```pml
-- too wide: hides (2,779) type bugs as "expected failure"
!assert.fail('boom')
handle ANY
endhandle

-- narrow: only an assertion failure counts
!assert.fail('boom')
handle (196, 1)
endhandle
```

**Separate "did it raise" from "did it raise the right thing"**:

```pml
define method .testBadAttributeRaisesSpecificCode(!assert is PmlAssert)
    !elem = object DBREF('/*')
    !elem.:NO_SUCH_ATTR = 1
    handle (196, 1)
        !assert.isTrue(!!error.text.matchWild('*NO_SUCH_ATTR*'), 'raise came from the wrong place: ' & !!error.text)
    elsehandle NONE
        !assert.fail('expected (196,1) to be raised')
    endhandle
endmethod
```

## Reference Tables

| What you see | Where it came from | Next action |
|---|---|---|
| your message | `PmlAssert.fail` | expectation mismatch — compare actual vs expected |
| `Equality check failed.` | `PmlAssert.fail` default | add a message with values |
| `(2,779)...` | PML runtime | type or name mismatch in test or code |
| `(61,2)...` | command processor | invalid construct in the `.pmlobj` |
| frame `In line N of <testfile>` | raise site | the assertion at line N |
| frame `Called from line N of <pmllib>` | caller chain | production code that called into the test path |
| `*** Error Line not available` | synthesised by C# | raise came from .NET, not compiled PML |
| empty runner list | discovery | [ch01](ch01-discovery-and-lifecycle.md) |

| Diagnostic need | Mechanism |
|---|---|
| assertion values | message string, built with `&` |
| substring check on a diagnostic | `.matchWild('*frag*')` |
| session error text after a trap | `!!error.text` |
| error code after a trap | `!!error.code` style is not portable; trap on the literal code instead |
| structured result for CI | `PmlTestRunner.run(...)` returns `ARRAY` (empty = pass) |

## Key Takeaways

1. A failure is `(196,1)` + four serialised fields; anything not in them is invisible at run time.
2. `(196,1)` is your assertion; other codes are the code under test and are findings, not noise.
3. No message = no failure report. Always pass one, and include actual and expected.
4. Narrow traps to the code you expect; `handle ANY` devalues every test it touches.
5. Run the offline gate first — a third of "failures" are actually discovery problems.
6. `.matchWild('*frag*')` is the string-substring idiom; `.find()` is for arrays.

## Connects To

- **Ch 1**: the discovery failures that masquerade as test failures.
- **Ch 2**: which assertion produced the message.
- **Ch 5**: DB errors that arrive as non-`(196,1)` codes.
- **Ch 6**: aggregating `ARRAY` results across a suite.
- **`aveva-dev-pml` ch04**: `!!error` structure and `ALPHA LOG` in general PML.
