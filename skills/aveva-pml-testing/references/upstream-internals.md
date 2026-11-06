# Upstream Internals — where each rule lives

Use this when the documented behaviour and the observed behaviour disagree. Every claim below was read from upstream `master` (v0.4.0 era, last commit 2020) and is cited by file and, where useful, line.

Repository layout that matters:

```
PmlUnit/
|-- TestCaseParser.cs           <- discovery: the file parse
|-- TestCase.cs                 <- TestCase + TestCollection + NameRegex
|-- Test.cs                     <- Test + NameRegex + TestStatus
|-- FileIndex.cs                <- walks PMLLIB, collects IndexFile objects
|-- IndexFile.cs                <- parses pml.index
|-- FileIndexTestCaseProvider.cs<- filters *test.pmlobj, swallows ParserException
|-- PmlTestRunner.cs            <- C# runner: calls the PML .pmlobj
|-- PmlError.cs / StackTrace.cs <- failure payload model
`-- PmlUnitAddin.cs             <- CAF addin wiring
pmllib/pml-unit/
|-- pmlassert.pmlobj            <- assertions (raises 196,1)
`-- pmltestrunner.pmlobj        <- execution + error marshalling
```

---

## Discovery rules and their sources

### File must end in `test.pmlobj`

`FileIndexTestCaseProvider.GetTestCases`:

```csharp
if (path.EndsWith("test.pmlobj", StringComparison.OrdinalIgnoreCase))
{
    try { result.Add(Parser.Parse(path)); }
    catch (ParserException) { }
    catch (FileNotFoundException) { }
}
```

Case-insensitive suffix match. Two consequences: `VesselDataTest.pmlobj` qualifies, and **any `ParserException` is swallowed with no logging** — the test case simply does not exist as far as the runner is concerned.

### Test-case name regex

`TestCase.cs` L13:

```csharp
internal static readonly Regex NameRegex = new Regex("^[a-z][a-z0-9]*$", RegexOptions.IgnoreCase);
```

Applied at L26–L27, which throws `ArgumentException` — **not** `ParserException`, so see the next section for why that matters.

### Test-method name regex

`Test.cs` L28–L29:

```csharp
if (!TestCase.NameRegex.IsMatch(name))
    throw new ArgumentException("Test names must start with a letter and only contain letters and digits", nameof(name));
```

Thrown from `TestCollection.Add`, which `SimpleTestCaseParser.Parse` calls as `result.Tests.Add(testCaseName, lineNumber)` — i.e. **during the parse**, not at run time.

The exception type is what makes this severe. `GetTestCases` catches only `ParserException` and `FileNotFoundException`:

```csharp
try { result.Add(Parser.Parse(path)); }
catch (ParserException) { }
catch (FileNotFoundException) { }
```

So an `ArgumentException` escapes `GetTestCases` → `TestRunnerControl.LoadTests()` → the addin constructor, which catches, logs to `Console.Error`, and **rethrows**. A single `.test_something()` can therefore stop the runner (and the addin) from loading at all, rather than just losing one test. The same applies to a test-case name that fails `TestCase.NameRegex`.

That severity is why the gate treats it as an error (E005) rather than a style note: the cost of one underscore is not "one skipped test", it is "no test runner".

### `.setup` / `.tearDown`

`SimpleTestCaseParser`:

```csharp
private static bool IsSetupMethod(string signature)
{
    string[] argumentTypes;
    var methodName = ParseSignature(signature, out argumentTypes);
    return methodName.Equals("setUp", StringComparison.OrdinalIgnoreCase)
        && argumentTypes.Length == 0;
}
```

Case-insensitive `setUp`, **zero arguments required**. `tearDown` is identical. A `.setup(!ctx is STRING)` is not recognised as a hook at all — it becomes an ordinary method.

### The signature parser

```csharp
private static string ParseSignature(string signature, out string[] argumentTypes)
{
    var startIndex = signature.IndexOf('(');
    var endIndex = signature.IndexOf(')');
    if (startIndex < 0 || endIndex < 0 || startIndex > endIndex)
        throw new ParserException();
    ...
}
```

Operates on a **single whitespace-normalised line**. `startIndex`/`endIndex` are the *first* `(` and the *first* `)`, so a nested parenthesis in a default value or a cast breaks it. Parameter types are taken as everything after the literal ` is `:

```csharp
var isIndex = argument.IndexOf(" is ", StringComparison.OrdinalIgnoreCase);
if (isIndex < 0) throw new ParserException();
return argument.Substring(isIndex + 4).Trim();
```

An untyped parameter → `ParserException` → the whole file is dropped (gate: W002 is the softer warning, because some legal PML uses untyped parameters in non-test methods).

### Comment handling

```csharp
if (inComment) { if (line.IndexOf("$)") >= 0) inComment = false; continue; }
else if (sanitized.StartsWith("$(")) { inComment = true; continue; }
```

Only `$(` … `$)` blocks are skipped. A `--` line is *not* skipped, so a commented-out `define method .testOld(...)` is still parsed and registered as a test. Documented in [ch01](../chapters/ch01-discovery-and-lifecycle.md); this is the code behind that claim.

### One `define object` per file

```csharp
else if (sanitized.StartsWith("define object ", StringComparison.OrdinalIgnoreCase))
{
    if (result != null) throw new ParserException();
    result = new TestCase(sanitized.Substring(14), fileName);
}
```

`Substring(14)` is `"define object "`.length — so the name is the rest of the line, untrimmed beyond the earlier whitespace normalisation. A trailing token becomes part of the name, and the name must then satisfy `NameRegex`, so a stray token usually fails the whole file.

---

## Index parsing

`IndexFile.ParseFile`:

```csharp
else if (line.StartsWith("/", StringComparison.Ordinal))
{
    directory = Path.Combine(baseDirectory, line.Substring(1));
    directory = directory.Replace('/', Path.DirectorySeparatorChar);
}
else if (directory != null)
{
    result[line] = Path.Combine(directory, line);
}
```

- `baseDirectory` is the index file's own folder.
- Entries before the first `/` line are discarded (`directory == null`).
- Files are keyed by **bare name**, case-insensitively (`StringComparer.OrdinalIgnoreCase`), so two indices listing the same file name resolve to whichever was added later.

`FileIndex` walks the `PMLLIB` value: split on `Path.PathSeparator` if present, else treat as a single directory if it exists, else split on spaces. Non-rooted entries are skipped. Missing `pml.index` in a directory → the whole directory contributes nothing.

---

## Execution

`pmllib/pml-unit/pmltestrunner.pmlobj`, `runInternal`:

```pml
define method .runInternal(!testCaseName is String, !testName is String, !hasSetup is Boolean, !hasTearDown is Boolean)

    !testCase = object $!<testCaseName>()
    if (!hasSetup) then
        !testCase.setup()
    endif
    !testCase.$!<testName>(object PmlAssert())
    handle ANY
        if (!hasTearDown) then
            !testCase.tearDown()
        endif
        return error
    elsehandle NONE
        if (!hasTearDown) then
            !testCase.tearDown()
        endif
    endhandle

endmethod
```

Read carefully:

- `!hasSetup` is the variable; the call happens when it is true. The flag comes from `TestCase.HasSetUp`, i.e. **from the file parse**, so it is a snapshot. Add a hook after the suite was parsed, skip the refresh, and the hook never runs.
- The guarded statement is `!testCase.$!<testName>(...)`. `handle ANY` **post-attaches** to it, so `tearDown` runs on both paths.
- `return error` inside the trap re-raises — that is what lets the outer `run` marshal the failure.
- Names are spliced through `$!<...>` dynamic expansion, which is why `NameRegex` exists.

`run` wraps it:

```pml
define method .run(!testCaseName is String, !testName is String, !hasSetup is Boolean, !hasTearDown is Boolean) is Array
    !this.runInternal(!testCaseName, !testName, !hasSetup, !hasTearDown)
    handle ANY
        return !this.marshalError()
    elsehandle NONE
        return object Array()
    endhandle
endmethod
```

Return contract: **empty ARRAY = pass**, otherwise the marshalled error. The C# side treats anything `is Hashtable` as a stack trace, and disposes anything `IDisposable`, so a pass returning `object Array()` falls through both checks and counts as success.

`marshalError`:

```pml
!result.append(!!error.text)
!result.append(!!error.line)
!result.append(!!error.command)
!result.appendArray(!!error.callstack)
```

Slot 1 = message, 2 = line, 3 = command, 4..n = call stack. `PmlError.FromList` then requires an **odd** count of stack strings (message + pairs of line-info/call-site) and throws `ArgumentException` if even — which is why a call stack that is empty gets synthesised into `*** Error Line not available` placeholders rather than being dropped.

---

## Failure model

`PmlError.FromList`:

```csharp
if (stackTrace.Count % 2 == 0)
    throw new ArgumentException("number of stack lines should be odd", nameof(stackTrace));
```

`StackFrame` parses each line with:

```csharp
var match = Regex.Match(lineInformation, @"^ *(?:In|Called from) line (\d+) of (.+)$");
if (!match.Success)
    throw new FormatException("Line information has an invalid format: " + lineInformation);
```

and finds the column by locating `^^` in the call-site string:

```csharp
int column = callSite.IndexOf("^^", StringComparison.Ordinal);
```

Consequences: the runner **throws** (rather than degrading) if PML ever changes its stack text; and the `^^` marker is the only column information — no marker, no caret in the UI.

`PmlAssert.fail` produces all of this from one call:

```pml
define method .fail(!message is String)
    !!messageFile.error(196, 1, !message)
endmethod
```

Column 1, code 196, message verbatim. That is the whole assertion failure protocol.

---

## Addin wiring

`PmlUnitAddin` constructs:

```csharp
var index = new FileIndex();
TestRunner = new PmlTestRunner(new ControlMethodInvoker(() => TestRunnerControl),
                               new FileIndexEntryPointResolver(index));
TestCaseProvider = new FileIndexTestCaseProvider(index);
Settings = new RegistrySettingsProvider();
TestRunnerControl = new TestRunnerControl(TestCaseProvider, TestRunner, Settings);
```

So the addin resolves `PMLLIB` **once at startup**. `RefreshIndex()` (which issues `pml index`) re-reads the *index files*, but the `FileIndex` object itself was built from the environment at construction — a `PMLLIB` change needs a product restart, while an index-file edit needs only a refresh.

`PmlTestRunner.RunInternal` calls:

```csharp
var error = InvokePmlMethod("run", testCase.Name, test.Name, testCase.HasSetUp, testCase.HasTearDown);
```

confirming the flags are parse-time facts, as described above.

---

## Where upstream and its README disagree

| Topic | README | Code |
|---|---|---|
| Hook spelling | `.setup()` / `.tearDown()` | parse matches `setUp` case-insensitively; the `.pmlobj` calls `.setup()` |
| Failure transport | "handle ANY / tearDown" sketch | full `return error` re-raise + `ARRAY` marshalling, because PDMS 12.1 cannot raise into .NET |
| Malformed test names | implied harmless | `ArgumentException` escapes both `catch` clauses in `GetTestCases`, so it fails the whole load, not one test |
| Hook invocation | "called for every test" | gated on a parse-time flag that goes stale without a refresh |
| Reload failures | silent | `TestRunnerControl.Reload` writes to `Console.WriteLine` and returns the case anyway |

When in doubt, the code wins; the gate is built on the code.
