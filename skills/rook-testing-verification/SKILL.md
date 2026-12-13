---
name: rook-testing-verification
description: Prove a Rook module: conformance, ModuleTestHost journeys, acceptance tests, package verification and repository gates. Use before claiming a module works, or when a Rook test or gate fails.
---

# Testing and verification

A Rook module has five proof rungs. Each proves something different; a green lower rung does not
imply the next one. Report the exact command and result, not "tests pass".

| Rung | Proves | Command |
|---|---|---|
| 1. Conformance | Shape: registration, ids, routes, game presence | `dotnet test` on the module test project |
| 2. Host journey | Real host/parser/dispatcher over an in-memory platform | `dotnet test` with `ModuleTestHost` tests |
| 3. Acceptance | Install/launch/content/save behavior on a temp root | module-owned test project |
| 4. Package | Manifest, project shape, tests, digest/signature/file list/dependencies, ABI, provenance, registry entry | `tools/rook audit <dir>` (native `rl dev audit`) then `rl module verify <archive-or-publish>` (trust) |
| 5. Repository gate | The whole repository's contract, baselines, packaging | `<owning repo>/gate.sh` |

## 0. Environment first

```bash
./tools/rook doctor
```

A contract mismatch, a missing SDK package or a contract-2 installed module set makes the rest of
the ladder meaningless. Use a clean module root:

```bash
clean=$(mktemp -d)
RL_MODULES="$clean" rl status
```

## 1. Conformance

```csharp
var report = ModuleConformance.Inspect(new AcmeModule(), services, ModuleKind.Game);
report.IsValid.Should().BeTrue(string.Join("; ", report.Issues.Select(i => i.Message)));
report.ModuleId.Should().Be("acme");
report.Commands.Should().ContainSingle();
```

Coverage: registration exception, plugin configuration exception, empty/duplicate group, duplicate
plugin/game/account/share/daemon id, empty provider/share id, `game.no-presence`, command missing
attribute/empty id/duplicate id/invalid payload type/undeclared root.

It does **not** prove manifest identity, ABI, signature, dependencies, activation, consent, handler
behavior or isolation. Those are loader/trust/acceptance concerns.

`Inspect` re-runs `Register`. Make registration idempotent: conformance followed by a real host
start will register the same module twice. Do not write files in `Register`.

If `Register` uses `services.Require<T>`, pass a seeded `ModuleServices`; the capture builder returns
a missing import for `IModuleBuilder` services. Seed at least `IStore` and a scoped `ModuleOptions`
for a module that reads them.

## 2. Host journey

`ModuleTestHost` builds the real `PluginHost`, the real CLI parser/dispatcher and an in-memory
platform. It is not a second launcher and not a sandbox.

```csharp
await using var host = await ModuleTestHost.StartAsync(new AcmeModule(),
    new ModuleTestHostOptions
    {
        MachineReadable = true,
        Services = services,
        Settings = ["RELIB_ACME_ROOT"],
        Configuration = new Dictionary<string, string>
        {
            ["RELIB_ACME_ROOT"] = tempRoot,
        },
    });

host.Commands.Select(c => c.Route).Should().BeEquivalentTo(
    "re.product/acme.status", "re.product/acme.play");

host.Games.Should().ContainSingle().Which.Id.Should().Be("eco:acme");
host.Host.State(new PluginId("re.product.acme")).Should().Be(PluginState.Active);

var run = await host.RunAsync("acme", "status");
run.Succeeded.Should().BeTrue(run.StandardError);
```

Options and defaults:

| Option | Default | Use |
|---|---|---|
| `Services` | new bag | Seed `ProductPaths`, `KernelWorkspace`, `HttpClient`, `ModuleOptions`, accounts |
| `TrustLevel` | `Signed` | Set the level a module's plugins receive |
| `Prompt` | `TestPrompt` (non-interactive) | Queue answers with `AnswerConfirm/Text/Secret/Selection` |
| `MachineReadable` / `PromptBridge` | false | Test `--json` and daemon prompt behavior |
| `Configuration` / `Settings` | empty | Declare exactly what the manifest declares |
| `ManifestPath` | null | Read `settings[]` from a manifest instead of duplicating the list |
| `SeedAccountServices` | true | Set false to test the "accounts module absent" composition |
| `Progress` / `Secrets` | recording/in-memory | Capture progress; the root vault is not published to services |

Seeded deterministic defaults: `InMemoryStore`, `InMemoryEvents`, `InMemoryJobs`,
`InMemorySecretVault`, `TestTimeProvider` (2024-01-01), `TestPlatformEnvironment` (user `tester`),
`TestProcessQuery` (nothing running), `TestJavaRuntimeProbe` (missing), temp `ProductPaths`,
`KernelWorkspace`, `ReconciliationWorkflow`, `LaunchWorkflow`, `PlayStatsService`, game/target/share/
party/server/account registries. `IProcessSessions` is a real `LocalProcessSessions` under the host
temp root. `HttpClient` is a real client unless you supply `TestHttpHandler`.

Useful fakes: `TestHttpHandler.Map(...)`, `TestAccounts`, `TestProcessSessions`,
`TestWorkspace`, `PinnedArchiveHarness`.

Dispose the host (`await using`). `host.Commands` is the registered surface, not the source file.
Use `host.ModuleStore`, not `host.Store`, for durable module components.

### Status contract assertions

Conformance checks shape, not product truth. Add these assertions to the host journey or a small
`GameStatusContractTests`:

- [ ] `ExternalStore` is non-empty and `ManagesInstall`/`ManagesLaunch` are false for a store-owned
      game.
- [ ] `ContributesInstances = false` implies `Instances` is empty and `SelectedInstanceId` is null.
- [ ] Every `Targets` id is unique; one install is not published as both `Global` and `Instance`.
- [ ] Every `ContentProfile.InstanceId` is a published target id (or `ContentInstanceIds.Single`).
- [ ] `Facts` keys do not look like credentials (`token`, `secret`, `password`, `ticket`, `key`)
      and no value is a known test token.
- [ ] `InspectAsync` called twice returns the same state and writes nothing.
- [ ] A missing store/game yields `Unavailable` or `NotInstalled`, not `Installed`.
- [ ] `NextCommand` matches an actually registered route.

These are module tests, not new platform conformance rules; they catch the misuse that shape checks
cannot see.

## 3. Acceptance

A host test proves wiring; acceptance proves the game's behavior. Use temp paths, never the real
user tree:

```csharp
var root = Path.Combine(Path.GetTempPath(), "acme-tests", Guid.NewGuid().ToString("N"));
var paths = new ProductPaths(
    Path.Combine(root, "data"), Path.Combine(root, "config"),
    Path.Combine(root, "cache"), Path.Combine(root, "run"));
var workspace = new KernelWorkspace(paths.KernelWorkspace);
```

Prove the journey your module claims:

- install: plan a step, apply, assert bytes/digest/journal; interrupt and assert one typed outcome;
- launch: preview equals started argv/env; consent refusal before start; detached session visible;
- content: list/plan/apply, consent refusal, stale plan, failed apply restore;
- save/backup: snapshot, mutate, restore; escape refused; remote digest mismatch fails;
- diagnostics/captures: bounded read, redaction, suffix/symlink rules.

Use canned bytes and a scripted process table. Do not hit a live store, catalog or game client in
a gate. A live check is opt-in and separate.

## 4. Package

Before packaging, validate the manifest contract and the host boundary:

```bash
rl module schema --output module.schema.json
./tools/rook compat ~/src/Acme.Game
./tools/rook verify ~/src/Acme.Game --tests
./tools/rook audit ~/src/Acme.Game --no-tests
# when a publish directory or archive exists:
rl module verify ~/src/Acme.Game/publish
rl module verify ./artifacts/modules/acme-0.1.0.tar.gz
```

`tools/rook schema` emits the exact JSON Schema bytes for an editor or CI. `tools/rook compat` is a
static host check: it compares `minHostApi`, manifest schema, declared contract, execution mode and
the current platform without loading the assembly. A hard incompatibility exits non-zero; a
declared `contractVersion` mismatch is only a warning because PE metadata is authoritative.

`tools/rook audit` delegates to `rl dev audit` and prints its native policy, source, package,
verify and registry checks with hard failures and warnings. It needs the optional native `dev`
module; without it the wrapper exits with the install path instead of running a second policy.
`tools/rook verify` delegates to `rl dev verify`; `--tests`/`--trust-mode` use `rl module verify`.

`rl module check <source> --tests` builds the project, runs its tests and checks the entry and
dependency ABI. `rl module verify <package>` is trust-only; it proves the manifest, digest,
signature, files and declared `after` dependencies. Add `--load` to either command to stage the
package in a temporary root and run the production loader; that proves entry and `Register` without
installing, but executes module code. Without `--load`, a wrong `entry` passes `verify` and fails
`install`. That is why host conformance comes first. Use `tools/rook check`/`verify` only as thin
wrappers; they add no validator.

For trust modes:

```bash
RL_MODULE_TRUST_MODE=pinned RL_MODULE_TRUST_KEY=$PWD/publisher-public.pem \
  rl module verify ./Acme.Game-0.1.0.tar.gz
```

## 5. Repository gate

| Repository | Command | Notes |
|---|---|---|
| `rook` | `./gate.sh` | Single authority: core gate, build, tests, baselines, packaging, smoke |
| `rook-core` | `./gate.sh` | ABI/approval baselines |
| `rook-games` | `./gate.sh` or `./gate.sh --game <id>` | One corner while iterating; full at the join |
| `rook-modules` | `./gate.sh` | Modules, registries, pack supply |
| workspace | `rook/workspace/verify.sh` | Seconds; state, locks, friction, consumers |
| workspace | `rook/workspace/train.sh` | Every managed gate; nightly/release |

Rules:

- Run the owning gate once, after the last edit, at the join. Do not run full `dotnet build`/`test`
  concurrently in the same tree; shared `obj/`/`bin/` makes results untrustworthy.
- Never hand-edit a test baseline or skip count. Regenerate with the repository script and commit it
  on its own.
- A scoped `--repo` verify is local evidence, not a workspace green claim.
- A green gate is engineering evidence, not a production-readiness claim.

## 6. Diagnosing a failure

| Symptom | First check |
|---|---|
| `NU1102`/`NU1603` for `0.1.0-pre` | Source mode uses project references or the local SDK feed; see `docs/COMPATIBILITY.md` |
| `MODULE_ABI_MISMATCH` | Module built for another contract major; rebuild |
| `game.no-presence` | `kind: "game"` without `AddGame`, or catalog ids mismatch |
| `command.root-undeclared` | Command root not in `Groups` |
| Command missing from help | It exists but was not registered; compare `host.Commands` with attributes |
| `ModuleOptions.Setting` throws | Name not in the manifest `settings` array |
| Host start throws about a dynamic root | A dynamic source uses a root the module did not declare |
| Status test hangs | Installed modules from another contract line; use `RL_MODULES` clean root |
| Test passes, install fails | `entry` type/ABI/assembly not what the manifest says; install loads code |
| `dev compat` says incompatible | `minHostApi`, schema, execution or platform does not match this host; fix the manifest, do not bypass the loader |
| Runtime failed after launch | `tools/rook logs --profile <profile>` (daemon log), then `--sessions` for child process logs |
| Gate red only in baselines | Regenerate deliberately; do not edit the file by hand |

## 7. Reporting

Write down:

1. the command as run, including environment variables;
2. the exit code;
3. the relevant output, not the whole log;
4. what the result proves and what it does not.

Never say "all tests pass" without the command. Never say "live-tested" because a fake passed.

## References

- [`references/host-fixtures.md`](references/host-fixtures.md) - host options, fakes, JSON helpers.
- [`references/gates.md`](references/gates.md) - gate scopes, baselines, workspace rules.
