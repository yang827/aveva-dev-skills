using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.CompilerServices;
using System.Text;
using Aveva.Pml;
using Aveva.Pml.Grammar;
using Aveva.Pml.Report;
using Aveva.Pml.SyntaxChecking;
using Irony;
using Irony.Parsing;

namespace PmlStudioCheck
{
    internal sealed class Diagnostic
    {
        public string Severity;
        public int Line;
        public int Column;
        public int Length;
        public string Message;
    }

    internal sealed class FileResult
    {
        public string Path;
        public string InternalError;
        public readonly List<Diagnostic> Diagnostics = new List<Diagnostic>();
    }

    internal sealed class Options
    {
        public string Path;
        public string StudioPath;
        public string PmlLib;
        public string OutFile;
        public bool Recurse;
        public bool Json;
        public bool Strict;
        public int MinLevel = 1; // 0 Info, 1 Warning, 2 Error
    }

    internal static class Program
    {
        private static readonly string[] SourceExtensions = new[]
        {
            ".pml", ".pmlobj", ".pmlfnc", ".pmlfrm", ".pmlcmd",
            ".pmlmac", ".mac", ".pmldat", ".pmldbg"
        };

        private static int Main(string[] args)
        {
            try
            {
                Console.OutputEncoding = new UTF8Encoding(false);
            }
            catch
            {
                // Console encoding is best-effort when output is redirected.
            }

            Options opt;
            string parseError;
            if (!TryParseArgs(args, out opt, out parseError))
            {
                if (parseError == "help")
                {
                    PrintUsage();
                    return 0;
                }
                Console.Error.WriteLine("pml-studio-check: " + parseError);
                Console.Error.WriteLine("Run with --help for usage.");
                return 1;
            }

            string exeDir = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location);
            string studioOverride = opt.StudioPath;
            if (string.IsNullOrWhiteSpace(studioOverride))
            {
                studioOverride = Environment.GetEnvironmentVariable("PML_STUDIO_HOME");
            }

            string appDir;
            string studioRoot;
            string runtimeSource;
            string resolveError;
            if (!ResolveRuntime(studioOverride, exeDir, out studioRoot, out appDir, out runtimeSource, out resolveError))
            {
                Console.Error.WriteLine("pml-studio-check: " + resolveError);
                return 1;
            }

            // Register the resolver BEFORE any method that references Aveva.Pml types is JITted.
            AppDomain.CurrentDomain.AssemblyResolve += delegate(object sender, ResolveEventArgs e)
            {
                string simpleName;
                try { simpleName = new AssemblyName(e.Name).Name; }
                catch { return null; }
                string[] probes = new[] { appDir, exeDir };
                foreach (string dir in probes)
                {
                    string candidate = Path.Combine(dir, simpleName + ".dll");
                    if (File.Exists(candidate))
                    {
                        try { return Assembly.LoadFrom(candidate); }
                        catch { }
                    }
                }
                return null;
            };

            return Checker.Run(opt, studioRoot, appDir, exeDir, runtimeSource);
        }

        private static bool TryParseArgs(string[] args, out Options opt, out string error)
        {
            opt = new Options();
            error = null;
            if (args.Length == 0)
            {
                error = "missing <path>";
                return false;
            }

            for (int i = 0; i < args.Length; i++)
            {
                string a = args[i];
                switch (a)
                {
                    case "--help":
                    case "-h":
                    case "/?":
                        error = "help";
                        return false;
                    case "--recurse":
                        opt.Recurse = true;
                        break;
                    case "--json":
                        opt.Json = true;
                        break;
                    case "--strict":
                        opt.Strict = true;
                        break;
                    case "--info":
                    case "--include-info":
                        opt.MinLevel = 0;
                        break;
                    case "--errors-only":
                        opt.MinLevel = 2;
                        break;
                    case "--min-level":
                        if (i + 1 >= args.Length) { error = "--min-level needs error|warning|info"; return false; }
                        int lvl;
                        if (!TryParseLevel(args[++i], out lvl)) { error = "invalid --min-level: " + args[i]; return false; }
                        opt.MinLevel = lvl;
                        break;
                    case "--studio":
                        if (i + 1 >= args.Length) { error = "--studio needs a directory"; return false; }
                        opt.StudioPath = args[++i];
                        break;
                    case "--pml-lib":
                        if (i + 1 >= args.Length) { error = "--pml-lib needs a directory"; return false; }
                        opt.PmlLib = args[++i];
                        break;
                    case "--out":
                        if (i + 1 >= args.Length) { error = "--out needs a file path"; return false; }
                        opt.OutFile = args[++i];
                        break;
                    default:
                        if (a.StartsWith("-", StringComparison.Ordinal))
                        {
                            error = "unknown option: " + a;
                            return false;
                        }
                        if (opt.Path != null)
                        {
                            error = "only one <path> is accepted";
                            return false;
                        }
                        opt.Path = a;
                        break;
                }
            }

            if (string.IsNullOrEmpty(opt.Path))
            {
                error = "missing <path>";
                return false;
            }
            return true;
        }

        private static bool TryParseLevel(string s, out int level)
        {
            switch ((s ?? "").Trim().ToLowerInvariant())
            {
                case "info": level = 0; return true;
                case "warning": case "warn": level = 1; return true;
                case "error": level = 2; return true;
                default: level = 1; return false;
            }
        }

        private static bool ResolveRuntime(string studioOverride, string exeDir, out string studioRoot, out string appDir, out string runtimeSource, out string error)
        {
            studioRoot = null;
            appDir = null;
            runtimeSource = null;
            error = null;

            // An explicit --studio / PML_STUDIO_HOME always wins over the bundled runtime.
            if (!string.IsNullOrWhiteSpace(studioOverride))
            {
                if (!ResolveStudio(studioOverride, out studioRoot, out appDir, out error)) return false;
                runtimeSource = "studio";
                return true;
            }

            // Default: the self-contained runtime shipped next to this exe.
            if (File.Exists(Path.Combine(exeDir, "Aveva.Pml.dll")) &&
                File.Exists(Path.Combine(exeDir, "Irony.dll")))
            {
                appDir = exeDir;
                studioRoot = exeDir;
                runtimeSource = "bundled";
                return true;
            }

            // Last resort for source checkouts that deleted bin\*.dll: a local Studio install.
            string fallback = @"D:\AVEVA PML Studio 1.1";
            if (ResolveStudio(fallback, out studioRoot, out appDir, out error))
            {
                runtimeSource = "studio";
                return true;
            }

            error = "no PML Studio runtime found: bundled Aveva.Pml.dll / Irony.dll are missing from '" + exeDir +
                    "' and no Studio installation was found at '" + fallback + "'. Restore the bundled DLLs or pass --studio <dir> / set PML_STUDIO_HOME.";
            return false;
        }

        private static bool ResolveStudio(string studioArg, out string studioRoot, out string appDir, out string error)
        {
            studioRoot = null;
            appDir = null;
            error = null;
            string full;
            try { full = Path.GetFullPath(studioArg); }
            catch (Exception ex) { error = "invalid Studio path '" + studioArg + "': " + ex.Message; return false; }

            if (File.Exists(Path.Combine(full, "Aveva.Pml.dll")))
            {
                appDir = full;
                studioRoot = Path.GetFullPath(Path.Combine(full, "..", ".."));
            }
            else
            {
                string candidate = Path.Combine(full, "Extensions", "Application");
                if (File.Exists(Path.Combine(candidate, "Aveva.Pml.dll")))
                {
                    appDir = candidate;
                    studioRoot = full;
                }
            }

            if (appDir == null)
            {
                error = "AVEVA PML Studio 1.1 not found at '" + full + "' (expected Extensions\\Application\\Aveva.Pml.dll). Pass --studio <dir> or set PML_STUDIO_HOME.";
                return false;
            }
            if (!File.Exists(Path.Combine(appDir, "Irony.dll")))
            {
                error = "Irony.dll not found in '" + appDir + "'";
                return false;
            }
            return true;
        }

        private static void PrintUsage()
        {
            Console.WriteLine("AVEVA PML Studio 1.1 syntax checker (Studio parser + AST semantic report)");
            Console.WriteLine();
            Console.WriteLine("Usage: pml-studio-check [options] <file-or-folder>");
            Console.WriteLine();
            Console.WriteLine("Options:");
            Console.WriteLine("  --recurse              recurse into subdirectories when <path> is a folder");
            Console.WriteLine("  --json                 emit JSON instead of text");
            Console.WriteLine("  --errors-only          print/count only Error diagnostics (same as --min-level error)");
            Console.WriteLine("  --info                 also include Info diagnostics (e.g. deprecation notes)");
            Console.WriteLine("  --min-level LEVEL      error | warning | info (default: warning)");
            Console.WriteLine("  --strict               exit 2 on warnings too (default: only errors fail the gate)");
            Console.WriteLine("  --studio <dir>         use Aveva.Pml.dll / Irony.dll from this Studio install dir (or its Extensions\\Application dir) instead of the bundled runtime");
            Console.WriteLine("  --pml-lib <dir>        PMLLIB root used for global lookup (default: bundled skill PMLLIB)");
            Console.WriteLine("  --out <file>           also write the report to a UTF-8 file");
            Console.WriteLine("  -h, --help             show this help");
            Console.WriteLine();
            Console.WriteLine("Exit codes: 0 clean (or warnings only without --strict), 2 findings, 1 tool/usage error.");
        }

        internal static bool IsSourceExtension(string ext)
        {
            return SourceExtensions.Contains((ext ?? "").ToLowerInvariant());
        }
    }

    internal static class Checker
    {
        private sealed class ParserSet
        {
            public readonly Parser Obj = new Parser(new PmlObjGrammar());
            public readonly Parser Fnc = new Parser(new PmlFncGrammar());
            public readonly Parser Frm = new Parser(new PmlFrmGrammar());
            public readonly Parser Cmd = new Parser(new PmlCmdGrammar());
            public readonly Parser Base = new Parser(new PmlGrammar());

            public Parser ForExtension(string ext)
            {
                switch ((ext ?? "").ToLowerInvariant())
                {
                    case ".pmlobj": return Obj;
                    case ".pmlfnc": return Fnc;
                    case ".pmlfrm": return Frm;
                    case ".pmlcmd": return Cmd;
                    default: return Base;
                }
            }
        }

        [MethodImpl(MethodImplOptions.NoInlining)]
        internal static int Run(Options opt, string studioRoot, string appDir, string exeDir, string runtimeSource)
        {
            string path;
            try { path = Path.GetFullPath(opt.Path); }
            catch (Exception ex)
            {
                Console.Error.WriteLine("pml-studio-check: invalid path '" + opt.Path + "': " + ex.Message);
                return 1;
            }

            List<string> files = new List<string>();
            if (File.Exists(path))
            {
                files.Add(path);
            }
            else if (Directory.Exists(path))
            {
                SearchOption so = opt.Recurse ? SearchOption.AllDirectories : SearchOption.TopDirectoryOnly;
                try
                {
                    files = Directory.EnumerateFiles(path, "*", so)
                        .Where(delegate(string f) { return Program.IsSourceExtension(Path.GetExtension(f)); })
                        .OrderBy(delegate(string f) { return f; }, StringComparer.OrdinalIgnoreCase)
                        .ToList();
                }
                catch (Exception ex)
                {
                    Console.Error.WriteLine("pml-studio-check: cannot enumerate '" + path + "': " + ex.Message);
                    return 1;
                }
            }
            else
            {
                Console.Error.WriteLine("pml-studio-check: path not found: " + path);
                return 1;
            }

            string pmlLib = opt.PmlLib;
            if (string.IsNullOrWhiteSpace(pmlLib))
            {
                string skillRoot = Path.GetFullPath(Path.Combine(exeDir, "..", "..", ".."));
                string bundled = Path.Combine(skillRoot, "PMLLIB");
                if (Directory.Exists(bundled)) pmlLib = bundled;
                else pmlLib = Environment.CurrentDirectory;
            }
            try { pmlLib = Path.GetFullPath(pmlLib); }
            catch (Exception ex)
            {
                Console.Error.WriteLine("pml-studio-check: invalid PMLLIB path '" + pmlLib + "': " + ex.Message);
                return 1;
            }
            if (!Directory.Exists(pmlLib))
            {
                Console.Error.WriteLine("pml-studio-check: PMLLIB directory not found: " + pmlLib);
                return 1;
            }

            List<FileResult> results = new List<FileResult>();
            int internalErrors = 0;
            if (files.Count > 0)
            {
                PmlFileIndex index;
                try { index = new PmlFileIndex(pmlLib, ""); }
                catch (Exception ex)
                {
                    Console.Error.WriteLine("pml-studio-check: cannot create PML file index for '" + pmlLib + "': " + ex.Message);
                    return 1;
                }

                ParserSet parsers = new ParserSet();
                foreach (string file in files)
                {
                    FileResult result = new FileResult();
                    result.Path = file;
                    try
                    {
                        string text = File.ReadAllText(file, Encoding.UTF8);
                        Parser parser = parsers.ForExtension(Path.GetExtension(file));
                        ParseTree tree = parser.Parse(text, Path.GetFileName(file));
                        if (tree == null)
                        {
                            result.InternalError = "parser returned null ParseTree";
                        }
                        else if (tree.Root == null)
                        {
                            CollectParserMessages(tree, result.Diagnostics);
                        }
                        else
                        {
                            try
                            {
                                Ast ast = new Ast(tree, index);
                                ReportIssues report = ast.AstReport as ReportIssues;
                                if (report == null)
                                {
                                    result.InternalError = "AstReport is not ReportIssues";
                                    CollectParserMessages(tree, result.Diagnostics);
                                }
                                else
                                {
                                    foreach (ReportMessage m in report.Messages)
                                    {
                                        result.Diagnostics.Add(new Diagnostic
                                        {
                                            Severity = NormalizeLevel(m.Level),
                                            // Studio's ReportMessage.Line/Column are 0-based
                                            // (VS TextSpan convention); present 1-based for editors/CLI.
                                            Line = m.Line + 1,
                                            Column = m.Column + 1,
                                            Length = m.Length,
                                            Message = Flatten(m.Message)
                                        });
                                    }
                                    // Do NOT call report.OrderAndTidy(): Studio's implementation removes
                                    // Error messages on lines that also carry a "Deprecated:" Info message.
                                    // Sort here so real syntax errors are always preserved and reported.
                                    result.Diagnostics.Sort(delegate(Diagnostic a, Diagnostic b)
                                    {
                                        int c = a.Line.CompareTo(b.Line);
                                        if (c != 0) return c;
                                        c = a.Column.CompareTo(b.Column);
                                        if (c != 0) return c;
                                        return Rank(b.Severity).CompareTo(Rank(a.Severity));
                                    });
                                }
                            }
                            catch (Exception ex)
                            {
                                result.InternalError = Flatten(ex.GetType().Name + ": " + ex.Message);
                                CollectParserMessages(tree, result.Diagnostics);
                            }
                        }
                    }
                    catch (Exception ex)
                    {
                        result.InternalError = Flatten(ex.GetType().Name + ": " + ex.Message);
                    }

                    if (!string.IsNullOrEmpty(result.InternalError)) internalErrors++;
                    results.Add(result);
                }
            }

            int errors = 0, warnings = 0, infos = 0, filesWithFindings = 0;
            foreach (FileResult fr in results)
            {
                bool hasFinding = false;
                foreach (Diagnostic d in fr.Diagnostics)
                {
                    if (Rank(d.Severity) < opt.MinLevel) continue;
                    hasFinding = true;
                    if (d.Severity == "Error") errors++;
                    else if (d.Severity == "Warning") warnings++;
                    else infos++;
                }
                if (hasFinding || !string.IsNullOrEmpty(fr.InternalError)) filesWithFindings++;
            }
            int clean = results.Count - filesWithFindings;

            bool failed = errors > 0 || (opt.Strict && warnings > 0) || internalErrors > 0;
            int exitCode = internalErrors > 0 ? 1 : (failed ? 2 : 0);

            string rendered = opt.Json
                ? RenderJson(opt, studioRoot, runtimeSource, pmlLib, results, files.Count, filesWithFindings, clean, errors, warnings, infos, internalErrors, exitCode)
                : RenderText(opt, results, files.Count, filesWithFindings, clean, errors, warnings, infos, internalErrors);

            if (!string.IsNullOrEmpty(opt.OutFile))
            {
                try
                {
                    string outFull = Path.GetFullPath(opt.OutFile);
                    string outDir = Path.GetDirectoryName(outFull);
                    if (!string.IsNullOrEmpty(outDir) && !Directory.Exists(outDir)) Directory.CreateDirectory(outDir);
                    File.WriteAllText(outFull, rendered, new UTF8Encoding(false));
                }
                catch (Exception ex)
                {
                    Console.Error.WriteLine("pml-studio-check: cannot write --out file: " + ex.Message);
                    return 1;
                }
            }
            Console.Write(rendered);
            return exitCode;
        }

        private static void CollectParserMessages(ParseTree tree, List<Diagnostic> target)
        {
            foreach (LogMessage pm in tree.ParserMessages)
            {
                int line = 0, col = 0;
                try
                {
                    // Irony SourceLocation is 0-based; present 1-based.
                    line = pm.Location.Line + 1;
                    col = pm.Location.Column + 1;
                }
                catch { }
                target.Add(new Diagnostic
                {
                    Severity = NormalizeLevel(pm.Level),
                    Line = line,
                    Column = col,
                    Length = 0,
                    Message = Flatten(pm.Message)
                });
            }
        }

        private static string NormalizeLevel(Irony.ErrorLevel level)
        {
            if (level == Irony.ErrorLevel.Error) return "Error";
            if (level == Irony.ErrorLevel.Warning) return "Warning";
            return "Info";
        }

        private static int Rank(string severity)
        {
            if (severity == "Error") return 2;
            if (severity == "Warning") return 1;
            return 0;
        }

        private static string Flatten(string s)
        {
            if (string.IsNullOrEmpty(s)) return "";
            return s.Replace("\r\n", " ").Replace('\r', ' ').Replace('\n', ' ').Trim();
        }

        private static string LevelName(int level)
        {
            if (level <= 0) return "Info";
            if (level == 1) return "Warning";
            return "Error";
        }

        private static string RenderText(Options opt, List<FileResult> results, int totalFiles, int filesWithFindings, int clean, int errors, int warnings, int infos, int internalErrors)
        {
            StringBuilder sb = new StringBuilder();
            sb.AppendLine("files: " + totalFiles.ToString(CultureInfo.InvariantCulture));
            if (totalFiles == 0) sb.AppendLine("no PML files found");
            foreach (FileResult fr in results)
            {
                foreach (Diagnostic d in fr.Diagnostics)
                {
                    if (Rank(d.Severity) < opt.MinLevel) continue;
                    sb.Append(d.Severity.ToUpperInvariant().PadRight(7));
                    sb.Append("  ");
                    sb.Append(fr.Path);
                    sb.Append(":");
                    sb.Append(d.Line.ToString(CultureInfo.InvariantCulture));
                    sb.Append(":");
                    sb.Append(d.Column.ToString(CultureInfo.InvariantCulture));
                    sb.Append(": ");
                    sb.AppendLine(d.Message);
                }
                if (!string.IsNullOrEmpty(fr.InternalError))
                {
                    sb.Append("INTERNAL  ");
                    sb.Append(fr.Path);
                    sb.Append(": ");
                    sb.AppendLine(fr.InternalError);
                }
            }
            sb.AppendLine();
            sb.Append("TOTAL ").Append(totalFiles.ToString(CultureInfo.InvariantCulture));
            sb.Append("  FILES_WITH_FINDINGS ").Append(filesWithFindings.ToString(CultureInfo.InvariantCulture));
            sb.Append("  ERRORS ").Append(errors.ToString(CultureInfo.InvariantCulture));
            sb.Append("  WARNINGS ").Append(warnings.ToString(CultureInfo.InvariantCulture));
            sb.Append("  INFO ").Append(infos.ToString(CultureInfo.InvariantCulture));
            sb.Append("  CLEAN ").Append(clean.ToString(CultureInfo.InvariantCulture));
            if (internalErrors > 0) sb.Append("  INTERNAL_ERRORS ").Append(internalErrors.ToString(CultureInfo.InvariantCulture));
            sb.AppendLine();
            return sb.ToString();
        }

        private static string RenderJson(Options opt, string studioRoot, string runtimeSource, string pmlLib, List<FileResult> results, int totalFiles, int filesWithFindings, int clean, int errors, int warnings, int infos, int internalErrors, int exitCode)
        {
            StringBuilder sb = new StringBuilder();
            sb.Append("{\n");
            sb.Append("  \"engine\": \"AVEVA PML Studio 1.1\",\n");
            sb.Append("  \"runtime\": \"").Append(JsonEscape(runtimeSource)).Append("\",\n");
            sb.Append("  \"studioPath\": \"").Append(JsonEscape(studioRoot)).Append("\",\n");
            sb.Append("  \"pmlLib\": \"").Append(JsonEscape(pmlLib)).Append("\",\n");
            sb.Append("  \"minLevel\": \"").Append(LevelName(opt.MinLevel)).Append("\",\n");
            sb.Append("  \"strict\": ").Append(opt.Strict ? "true" : "false").Append(",\n");
            sb.Append("  \"files\": [");
            bool firstFile = true;
            foreach (FileResult fr in results)
            {
                List<Diagnostic> kept = fr.Diagnostics.Where(delegate(Diagnostic d) { return Rank(d.Severity) >= opt.MinLevel; }).ToList();
                if (kept.Count == 0 && string.IsNullOrEmpty(fr.InternalError)) continue;
                if (!firstFile) sb.Append(",");
                firstFile = false;
                sb.Append("\n    {\n");
                sb.Append("      \"path\": \"").Append(JsonEscape(fr.Path)).Append("\",\n");
                sb.Append("      \"internalError\": ");
                if (string.IsNullOrEmpty(fr.InternalError)) sb.Append("null");
                else sb.Append("\"").Append(JsonEscape(fr.InternalError)).Append("\"");
                sb.Append(",\n      \"diagnostics\": [");
                bool firstDiag = true;
                foreach (Diagnostic d in kept)
                {
                    if (!firstDiag) sb.Append(",");
                    firstDiag = false;
                    sb.Append("\n        {\"severity\": \"").Append(d.Severity).Append("\"");
                    sb.Append(", \"line\": ").Append(d.Line.ToString(CultureInfo.InvariantCulture));
                    sb.Append(", \"column\": ").Append(d.Column.ToString(CultureInfo.InvariantCulture));
                    sb.Append(", \"length\": ").Append(d.Length.ToString(CultureInfo.InvariantCulture));
                    sb.Append(", \"message\": \"").Append(JsonEscape(d.Message)).Append("\"}");
                }
                if (!firstDiag) sb.Append("\n      ");
                sb.Append("]\n    }");
            }
            if (!firstFile) sb.Append("\n  ");
            sb.Append("],\n");
            sb.Append("  \"summary\": {\"files\": ").Append(totalFiles.ToString(CultureInfo.InvariantCulture));
            sb.Append(", \"filesWithFindings\": ").Append(filesWithFindings.ToString(CultureInfo.InvariantCulture));
            sb.Append(", \"clean\": ").Append(clean.ToString(CultureInfo.InvariantCulture));
            sb.Append(", \"errors\": ").Append(errors.ToString(CultureInfo.InvariantCulture));
            sb.Append(", \"warnings\": ").Append(warnings.ToString(CultureInfo.InvariantCulture));
            sb.Append(", \"infos\": ").Append(infos.ToString(CultureInfo.InvariantCulture));
            sb.Append(", \"internalErrors\": ").Append(internalErrors.ToString(CultureInfo.InvariantCulture));
            sb.Append("},\n");
            sb.Append("  \"exitCode\": ").Append(exitCode.ToString(CultureInfo.InvariantCulture)).Append("\n");
            sb.Append("}\n");
            return sb.ToString();
        }

        private static string JsonEscape(string s)
        {
            if (s == null) return "";
            StringBuilder sb = new StringBuilder(s.Length + 16);
            foreach (char c in s)
            {
                switch (c)
                {
                    case '"': sb.Append("\\\""); break;
                    case '\\': sb.Append("\\\\"); break;
                    case '\b': sb.Append("\\b"); break;
                    case '\f': sb.Append("\\f"); break;
                    case '\n': sb.Append("\\n"); break;
                    case '\r': sb.Append("\\r"); break;
                    case '\t': sb.Append("\\t"); break;
                    default:
                        if (c < 0x20) sb.Append("\\u").Append(((int)c).ToString("x4", CultureInfo.InvariantCulture));
                        else sb.Append(c);
                        break;
                }
            }
            return sb.ToString();
        }
    }
}
