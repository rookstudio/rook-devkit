# Host test fixtures

Source: `rook/src/Re.Module.Testing/ModuleTestHost.cs`, `Fixtures.cs`, `PinnedArchive.cs`.

## `ModuleTestHost`

```csharp
await using var host = await ModuleTestHost.StartAsync(module, options, ct);

host.Host                 // PluginHost; State(PluginId)
host.Commands             // IReadOnlyList<ModuleCommand> after activation
host.Games                // static AddGame contributions
host.ListGamesAsync(ct)   // registry snapshot, re-queries providers
host.GameStatuses         // live IGameStatusRegistry
host.DoctorProbes         // AddDoctorProbe contributions
host.DaemonKinds          // AddDaemonHandler kinds (handlers recorded, not wired)
host.AccountProviders     // after configuration
host.ShareGames           // after configuration
host.Services             // the bag passed to Configure
host.Store                // raw in-memory store
host.ModuleStore          // versioned store modules see; seed durable state here
host.Events, host.Jobs, host.Secrets, host.Prompt, host.Progress
host.Paths                // ProductPaths under a temp root
host.Workspace            // KernelWorkspace
host.Reconciliation, host.Launch
host.Time                 // TestTimeProvider

ModuleRun host.RunAsync(params string[] args)
// ExitCode, StandardOutput, StandardError, Succeeded
```

`StartAsync` performs the real sequence: seed services, create `PluginHost`, register
`PlatformVocabularyPlugin` at `Trusted`, call `module.Configure`, admit dynamic command sources, apply
account/share/game contributions, add plugins at `options.TrustLevel`, build, capture declarations,
build the real `ReCliApplication` (`Name = "rl"`, `Terminal = Plain`). Dispose deactivates and
deletes the temp root.

## Options

| Option | Type / default | Effect |
|---|---|---|
| `Services` | `ModuleServices?` | Pre-seeded services survive; only missing ones are filled |
| `TrustLevel` | `Signed` | Level for module plugins; vocabulary stays `Trusted` |
| `Prompt` | `TestPrompt` | Non-interactive; empty queue takes the declared default |
| `MachineReadable` | false | `--json` mode |
| `PromptBridge` | false | Real answer channel (daemon) |
| `Configuration` | empty | `ModuleOptions.Setting` values |
| `Settings` | empty | Declared setting names; wins over manifest |
| `ManifestPath` | null | File or directory; reads `settings[]` |
| `SeedAccountServices` | true | False keeps the account stack absent |
| `Progress` | `RecordingProgress` | `IPlayStats`/operation progress |
| `Secrets` | `InMemorySecretVault` | Root vault; not published to services |

Settings precedence: explicit `Settings` -> `ManifestPath.settings[]` -> pre-seeded
`ModuleOptions.DeclaredSettings` -> none.

## Fakes

| Fixture | API |
|---|---|
| `TestPrompt` | `AnswerConfirm(bool)`, `AnswerText(string?)`, `AnswerSecret(string?)`, `AnswerSelection(int?)`, `Calls`, `IsInteractive` |
| `RecordingProgress` | `Events` |
| `TestTimeProvider` | `UtcNow`, `Advance(TimeSpan)` |
| `TestPlatformEnvironment` | `SetVariable`, `SetFolder`, `UserName`, `IsWindows`, `IsLinux` |
| `TestProcessQuery` | `Set(processName, params int[] pids)` |
| `TestJavaRuntimeProbe` | `OnInspect` |
| `TestHttpHandler` | `Map(predicate, response)`, `Map(uri, content, status, contentType, method)`, `CreateClient(Uri?)`, `Requests`; unmatched -> 404 `no test route for ...` |
| `TestAccounts` | `Store`, `Repository`, `Providers`, `Vault`, `Service`, `ProvideTo(services)` |
| `RecordingGameProgress` | `Events` |
| `TestProcessSessions` | real `LocalProcessSessions` under a temp root |
| `TestWorkspace` | `Root`, `At(...)`, `CreateDirectory`, `Write`, `Read`; deletes recursively |
| `PinnedArchive` | `Path`, `Sha256`, `VerifyAsync`; `PinnedArchiveHarness.PlanAsync/ApplyAsync/PlanFomodAsync` |

## Fixture pattern

```csharp
internal sealed class AcmeModuleFixture : IAsyncDisposable
{
    public ModuleTestHost Host { get; private set; } = null!;
    public string Root { get; private set; } = null!;

    public static async Task<AcmeModuleFixture> StartAsync(bool installed = true)
    {
        var fixture = new AcmeModuleFixture();
        fixture.Root = Path.Combine(Path.GetTempPath(), "acme-tests",
            Guid.NewGuid().ToString("N"));
        var paths = new ProductPaths(
            Path.Combine(fixture.Root, "data"),
            Path.Combine(fixture.Root, "config"),
            Path.Combine(fixture.Root, "cache"),
            Path.Combine(fixture.Root, "run"));

        var services = new ModuleServices();
        services.Provide(paths);
        services.Provide(new HttpClient(new TestHttpHandler(...)));
        services.Provide(new KernelWorkspace(paths.KernelWorkspace));

        fixture.Host = await ModuleTestHost.StartAsync(new AcmeModule(),
            new ModuleTestHostOptions
            {
                Services = services,
                MachineReadable = true,
                Settings = ["RELIB_ACME_ROOT"],
                Configuration = new Dictionary<string, string>
                {
                    ["RELIB_ACME_ROOT"] = fixture.Root,
                },
            });
        return fixture;
    }

    public async Task<ModuleRun> Ok(params string[] args)
    {
        var run = await Host.RunAsync(args);
        run.Succeeded.Should().BeTrue(run.StandardError);
        return run;
    }

    public async ValueTask DisposeAsync()
    {
        await Host.DisposeAsync();
        try { Directory.Delete(Root, recursive: true); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }
}
```

## JSON helpers

The envelope is `data.succeeded`, `data.fields[]`, `data.payload`, `data.payloadType`,
`data.error`, root `diagnostics`. A typical fixture:

```csharp
public static JsonElement Data(ModuleRun run) =>
    JsonDocument.Parse(run.StandardOutput).RootElement.GetProperty("data");

public static string? ErrorCode(ModuleRun run) =>
    Data(run).TryGetProperty("error", out var error) ? error.GetProperty("code").GetString() : null;

public static string? Field(ModuleRun run, string label) =>
    Data(run).GetProperty("fields").EnumerateArray()
        .FirstOrDefault(f => f.GetProperty("label").GetString() == label)
        .GetProperty("value").GetString();
```

## Gotchas

- Dispose the host; plugins and temp roots leak otherwise.
- `RunAsync` clears writers and swaps `AnsiConsole.Console`; do not run host commands from parallel
  test classes unless you own the console.
- `host.Commands` is the registered set. A `[Command]` class never passed to `AddCommand(s)` is
  invisible (and conformance can catch a missing root, not a missing registration).
- A dynamic source added during `Configure` may only use a root the module's `Groups` declares.
- `ModuleOptions.Setting` throws for an undeclared name. Use `ManifestPath` or the exact list.
- `Host.Secrets` is not in `Services`; a plugin reaches only its scoped view.
- A real `HttpClient` is seeded; a module that fetches will hit the network unless you inject
  `TestHttpHandler.CreateClient()`.
