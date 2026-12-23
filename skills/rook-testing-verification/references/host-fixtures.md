# Host test fixtures

Source: `rook/src/Re.Module.Testing/ModuleTestHost.cs`, `Fixtures.cs`, `PinnedArchive.cs`.

## `ModuleTestHost`
`await using var host = await ModuleTestHost.StartAsync(module, options, ct);`
Properties: `Host` (`PluginHost`; `State(PluginId)`), `Commands` (activated `ModuleCommand`s), `Games` (static `AddGame`), `ListGamesAsync(ct)` (registry snapshot, re-queries providers), `GameStatuses`, `DoctorProbes`, `DaemonKinds` (handlers recorded, not wired), `AccountProviders`, `ShareGames`, `Services`, `Store` (raw in-memory), `ModuleStore` (versioned store modules see; seed durable state), `Events`/`Jobs`/`Secrets`/`Prompt`/`Progress`, `Paths` (`ProductPaths` temp root), `Workspace`, `Reconciliation`, `Launch`, `Time` (`TestTimeProvider`). `ModuleRun host.RunAsync(params string[] args)` exposes `ExitCode`, `StandardOutput`, `StandardError`, `Succeeded`.
`StartAsync` performs real sequence: seed services, create `PluginHost`, register `PlatformVocabularyPlugin` at `Trusted`, call `module.Configure`, admit dynamic command sources, apply account/share/game contributions, add plugins at `options.TrustLevel`, build, capture declarations, build real `ReCliApplication` (`Name="rl"`, `Terminal=Plain`). Dispose deactivates and deletes temp root.

## Options
| Option | Type/default | Effect |
|---|---|---|
| `Services` | `ModuleServices?` | Pre-seeded survive; missing filled |
| `TrustLevel` | `Signed` | Module plugin trust; vocabulary stays `Trusted` |
| `Prompt` | `TestPrompt` | Non-interactive; empty queue takes declared default |
| `MachineReadable` / `PromptBridge` | false | `--json` mode / real answer channel (daemon) |
| `Configuration` / `Settings` | empty | `ModuleOptions.Setting` values / declared names; wins over manifest |
| `ManifestPath` | null | File/directory; reads `settings[]` |
| `SeedAccountServices` | true | False keeps account stack absent |
| `Progress` / `Secrets` | `RecordingProgress` / `InMemorySecretVault` | `IPlayStats`/operation progress; root vault not published to services |

Settings precedence: explicit `Settings` -> `ManifestPath.settings[]` -> pre-seeded `ModuleOptions.DeclaredSettings` -> none.

## Fakes and pattern
`TestPrompt` (`AnswerConfirm/Text/Secret/Selection`, `Calls`, `IsInteractive`); `RecordingProgress` (`Events`); `TestTimeProvider` (`UtcNow`, `Advance`); `TestPlatformEnvironment` (`SetVariable`, `SetFolder`, `UserName`, `IsWindows`, `IsLinux`); `TestProcessQuery` (`Set(processName, params int[] pids)`); `TestJavaRuntimeProbe` (`OnInspect`); `TestHttpHandler` (`Map(predicate, response)`, `Map(uri, content, status, contentType, method)`, `CreateClient(Uri?)`, `Requests`; unmatched -> 404 `no test route for ...`); `TestAccounts` (`Store`, `Repository`, `Providers`, `Vault`, `Service`, `ProvideTo(services)`); `RecordingGameProgress` (`Events`); `TestProcessSessions` (real `LocalProcessSessions` temp root); `TestWorkspace` (`Root`, `At`, `CreateDirectory`, `Write`, `Read`; recursive delete); `PinnedArchive` (`Path`, `Sha256`, `VerifyAsync`; `PinnedArchiveHarness.PlanAsync/ApplyAsync/PlanFomodAsync`).
Fixture pattern: class implements `IAsyncDisposable`; `StartAsync` creates temp `Root`, `ProductPaths(data, config, cache, run)`, `ModuleServices` with provided `ProductPaths`, `HttpClient(new TestHttpHandler(...))`, `KernelWorkspace`, then `ModuleTestHost.StartAsync(new AcmeModule(), new ModuleTestHostOptions { Services = services, MachineReadable = true, Settings = ["RELIB_ACME_ROOT"], Configuration = { ["RELIB_ACME_ROOT"] = Root } })`; `Ok(args)` asserts `Host.RunAsync(args).Succeeded`; `DisposeAsync` disposes host and deletes `Root` catching `IOException`/`UnauthorizedAccessException`.
Envelope: `data.succeeded`, `data.fields[]`, `data.payload`, `data.payloadType`, `data.error`, root `diagnostics`. Helpers: `Data(run) => JsonDocument.Parse(run.StandardOutput).RootElement.GetProperty("data")`; `ErrorCode(run)` -> `data.error.code`; `Field(run, label)` -> matching `data.fields[]` value.

## Gotchas
Dispose host (plugins/temp roots leak). `RunAsync` clears writers/swaps `AnsiConsole.Console`; no parallel host commands unless you own console. `host.Commands` is registered set; a `[Command]` class never passed to `AddCommand(s)` is invisible (conformance catches missing root, not missing registration). Dynamic source added during `Configure` only uses a root in module `Groups`. `ModuleOptions.Setting` throws for undeclared name; use `ManifestPath` or exact list. `Host.Secrets` is not in `Services`; plugin reaches only scoped view. Real `HttpClient` seeded; inject `TestHttpHandler.CreateClient()` to avoid network.
