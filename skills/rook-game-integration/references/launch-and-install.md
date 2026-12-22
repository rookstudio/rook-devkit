# Install, plan and launch

Two paths exist. Pick one per effect and say which one owns recovery.

| Path | When | Guarantees |
|---|---|---|
| Kernel-mediated | Launcher-managed files, content, process start | Declared read/write set, journal, capability, recovery, sealed roots |
| Module-owned / external handoff | A store owns install or process, or the game cannot express an effect as a step | The module or store owns cleanup; the kernel does not reconcile it |

A game that uses the kernel for a write gets the kernel's guarantees. A game that performs its own
write is responsible for its own cleanup; do not describe it as kernel-recovered.

## Kernel plan

A reconcilable subject returns `PlannedStep`s. Each step declares:

- a `StepId` and one `StepEnvelope`;
- effects (`FileSystem`/`fs.write`, `FileDelete`/`fs.delete`, network/fetch, process) with a relative
  target and declared root;
- reversibility and interruptibility;
- an optional payload (bytes/digest) and a promise for the resulting content;
- exactly one storage root per step. A plan that needs two roots in one atomic step splits.

```csharp
new PlannedStep(
    new StepEnvelope(
        new StepId("acme:enabled"),
        [new Effect(EffectKinds.FileSystem, "enabled.json", Write: true)],
        Reversibility.Compensable,
        Interruptible: true,
        new Payload("acme/enabled@1", bytes))
    { Root = layout.DataRoot },
    new Dictionary<string, string>(StringComparer.Ordinal)
    { ["enabled.json"] = Promise.Of(bytes) })
```

Rules:

- The storage boundary declares absolute `fs` roots; a target that escapes its root is refused with
  `realm.escape`.
- A delete is `EffectKinds.FileDelete` (`fs.delete`), a write effect, covered by the same grant.
- Declare every network prefix the planner may ask for before consent. A plan must not reach an
  undeclared host.
- Never write outside the boundary. A game's own config under `~/.config` is still a declared root.
- A plan is a preview. Do not write during `PlanAsync`.
- Recovery: an interrupted operation has one typed outcome; do not add a second journal.

A game that cannot express an effect as a step is not reconcilable. It can still expose a command
or hand off to a store.

## Launch description

`ILaunchable.DescribeAsync(EntityRef subject, LaunchRequest request, ct)` returns the exact process:

```csharp
new LaunchDescription(
    executable: program,
    arguments: [.. args, .. extra],
    workingArea: install.GameDir,
    areas: new Dictionary<string, string>(StringComparer.Ordinal),
    secrets: new Dictionary<string, SecretRef>(StringComparer.Ordinal)
    {
        ["${acme_session}"] = sessionRef,
    },
    ownership: ProcessOwnership.Platform,
    caveat: null,
    hooks: null,
    environment: new Dictionary<string, string>(StringComparer.Ordinal)
    {
        ["ACME_MODE"] = "online",
        ["ACME_TOKEN"] = "${acme_session}",
    },
    play: new PlayDescriptor("eco:acme", "Acme", subject.Id, subject.Id,
        request.Identity?.Id, Tracking: PlayTracking.Supervised));
```

`StartAsync(subject, request, approved, starter, ct)` receives that exact description and must
start it verbatim. Re-planning in the start path makes a network read part of consent and lets the
started process diverge from the preview. If the description no longer matches, refuse; do not
silently rebuild it.

Fields:

- `Ownership`: `Platform` (Rook supervises), `Detached` (daemon watches without waiting),
  `External` (store owns it).
- `Areas`: named non-secret paths (home, saves, logs) that the process may use.
- `Secrets`: references resolved at the process boundary. The value never enters the plan.
- `Environment`: non-secret additions; a value may name a secret placeholder.
- `Caveat`: visible warning, for example "requires an online account".
- `Hooks`: post-exit work; a launch with hooks cannot detach.
- `Play`: always set it. The platform records the session at the launch boundary. A module must not
  keep its own playtime counter.

## Launch identity

`LaunchRequest.Identity` is typed:

- `LaunchIdentity.Default` - the ecosystem selection;
- `LaunchIdentity.Named(id)` - explicit account/profile;
- `LaunchIdentity.Anonymous` - no identity, even when one is selected.

`Offline` is a separate flag for an offline execution mode; a game with no offline mode ignores it.
An account-aware game asks only at the boundary. Use the shared
`IAccountLaunchWorkflow.LaunchAsync(request, AccountLaunchMaterialRequest(accountId, capability,
parameters?, placeholders?), ct)` seam so in-process and guest modules use the same placeholder
mapping: the host acquires material, injects secret `LaunchSecretMaterial` placeholders at the
process boundary, returns only explicitly non-secret visible facts, and disposes the lease. In a
guest, declare the capability in manifest `capabilities`, ensure the account is selected/authorized
and keep each secret material name mapped to a distinct placeholder; direct guest broker
material/token calls remain refused. In-process modules may also call
`LaunchWorkflow.LaunchAsync(request, materials, ct)` directly with leased handles.

## Detached launches and durable sessions

- Daemon launches detach by default; `rl launch --detach` asks for the same from the CLI.
- The command returns once the OS accepted the process. A durable process session is recorded under
  the runtime `processes` directory.
- `rl session list|show|logs|stop` works from another process or after a daemon restart.
- A launch with post-exit hooks cannot detach: explicit `--detach` refuses `launch.detach-hooks`;
  the daemon keeps it supervised so hooks run in order.
- A sidecar (netplay, emulator frontend) should be a durable process session, not a task that dies
  with the CLI.

## Store handoffs

A store-owned game does not implement `ILaunchable`; its play command:

1. runs the shared launch gate (`IGameLaunchGate`) when content/update policy applies;
2. asks the store to start the game (Steam `steam://rungameid/<app>` or the store CLI);
3. returns `CommandExecution.ExternalHandoff` and a result that names the handoff;
4. does not invent an exit code or a session duration.

`ProcessOwnership.External` is for a process Rook does not supervise. The status card says
`ExternalStore` and does not claim `ManagesLaunch`.

Never start a Steam-owned game's executable directly. It bypasses Steam auth, DRM, updates and the
platform's handoff consent. Use `SteamClient.LaunchAsync` (or the store's own launch command) and
return an external-handoff result.

## External installs and imports

Do not hand-scan another launcher's paths. Compose `Re.GameKit.Installs`:

- `IExternalInstallProvider.Discover(context)` returns neutral candidates for one launcher family
  (official, Flatpak, a known launcher, an explicit tree).
- `ExternalInstallDiscovery.Discover(providers, context)` removes duplicates, reports every
  searched root and isolates a provider failure.
- `ILauncherImportSource.Read(context)` returns profiles another launcher owns; it never writes.

Providers are read-only. The game maps a candidate to its own instance record and keeps
game-specific path rules in one support type, not in every provider. Hytale is the reference
composition.

## Consent and refusal

- Install needs network/write grants; launch needs `--allow-launch`; destruction needs `--yes`.
- A refusal is `LaunchRefusal(Code, Message, Next)` or a typed `ProductError`; a surface reads the
  code and the fixing command.
- A dry run returns the same `Preview` as an approved launch. Do not call the ecosystem twice to
  render argv.
- A failed mandatory update is the only pre-launch block; a content check failure is a warning.
  `GameUpdateSettingKeys.Strict` turns a failed mandatory check into a block only for a game that
  declares `RequiresCurrentVersion`.

## Verification

- Plan: assert steps, effects, roots, digests and refusal of an escaping target.
- Apply: assert journalled bytes, file modes and a failed apply's recoverable state.
- Launch: assert the preview equals the started argv/env, the process is supervised, and a missing
  consent refuses before `StartAsync`.
- Detach: assert the process session survives the command and `session stop` closes the play
  session.
- Store handoff: assert the store command and that no local process is claimed.
- Crash: interrupt between intent and outcome and assert one typed recovery result.
