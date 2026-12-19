using System.Runtime.Loader;
using System.Text.Json;

if (args.Length != 3)
    throw new ArgumentException("Expected the project, Ludork checkout and built Ludork.dll paths.");

string project = args[0];
string plugin = Path.Combine(args[1], "Plugins", "OfficialResourceCleanup");
string editor = args[2];
string[] builtIns = new[] { "BuiltInResourceDirectories.list", "NativeResources.list" }
    .SelectMany(name => File.ReadLines(Path.Combine(plugin, name)))
    .Select(line => line.Trim())
    .Where(line => line.Length != 0 && !line.StartsWith('#'))
    .Distinct(StringComparer.Ordinal).ToArray();
string[] keep = File.ReadAllLines(Path.Combine(project, "EditorCache", "ResourceCleanupKeep.list"));

// The menu and this read-only command use the same editor scanner, which has no public CLI.
// Isolate editor dependencies from the console runtime (in particular System.Text.Json).
AssemblyLoadContext context = new("Ludork");
context.Resolving += (loader, name) =>
{
    string file = Path.Combine(Path.GetDirectoryName(editor)!, name.Name + ".dll");
    return File.Exists(file) ? loader.LoadFromAssemblyPath(file) : null;
};
Type scanner = context.LoadFromAssemblyPath(editor).GetType("Ludork.Services.ResourceCleanupScanner", true)!;
object snapshot = scanner.GetMethod("Scan")!.Invoke(Activator.CreateInstance(scanner),
    [project, builtIns, keep, null, CancellationToken.None])!;
object report = snapshot.GetType().GetProperty("Report")!.GetValue(snapshot)!;
Console.WriteLine(JsonSerializer.Serialize(report));
