# Install, plan and launch

Two paths; pick one per effect and say who owns recovery. Kernel-mediated (launcher-managed files/content/process): declared read/write set, journal, capability, recovery, sealed roots. Module-owned/external handoff (store owns install/process or effect cannot be a step): module/store owns cleanup; kernel does not reconcile. Never describe module-owned write as kernel-recovered.

## Kernel plan
Reconcilable subject returns `PlannedStep`s; each declares `StepId` + one `StepEnvelope`; effects (`FileSystem`/`fs.write`, `FileDelete`/`fs.delete`, network/fetch, process) with relative target + declared root; reversibility/interruptibility; optional payload bytes/digest + promise; exactly one storage root per step (split if two roots atomically needed).
```csharp
new PlannedStep(new StepEnvelope(new StepId("acme:enabled"),
    [new Effect(EffectKinds.FileSystem, "enabled.json", Write: true)], Reversibility.Compensable, Interruptible: true,
    new Payload("acme/enabled@1", bytes)) { Root = layout.DataRoot },
    new Dictionary<string,string>(StringComparer.Ordinal) { ["enabled.json"] = Promise.Of(bytes) })
```
- Storage boundary declares absolute `fs` roots; escaping target refused `realm.escape`. Delete is `EffectKinds.FileDelete` (`fs.delete`), write effect under same grant. Declare every network prefix before consent; never reach undeclared host. Never write outside boundary (game config under `~/.config` is still declared root). Plan is preview: no writes during `PlanAsync`; interrupted operation has one typed outcome, no second journal. Effect not expressible as step is not reconcilable -> command/store handoff.

## Launch description
`ILaunchable.DescribeAsync(EntityRef subject, LaunchRequest request, ct)` returns exact process:
```csharp
new LaunchDescription(executable: program, arguments: [.. args, .. extra], workingArea: install.GameDir,
    areas: new Dictionary<string,string>(StringComparer.Ordinal),
    secrets: new Dictionary<string, SecretRef>(StringComparer.Ordinal) { ["${acme_session}"] = sessionRef },
    ownership: ProcessOwnership.Platform, caveat: null, hooks: null,
    environment: new Dictionary<string,string>(StringComparer.Ordinal) { ["ACME_MODE"] = "online", ["ACME_TOKEN"] = "${acme_session}" },
    play: new PlayDescriptor("eco:acme", "Acme", subject.Id, subject.Id, request.Identity?.Id, Tracking: PlayTracking.Supervised))
```
`StartAsync(subject, request, approved, starter, ct)` receives exact description and starts verbatim; re-planning in start makes network read part of consent and lets process diverge; if description no longer matches, refuse, never silently rebuild. `Ownership`: `Platform` (Rook supervises), `Detached` (daemon watches without waiting), `External` (store owns). `Areas`: named non-secret paths. `Secrets`: refs resolved at process boundary, value never enters plan. `Environment`: non-secret additions; value may name secret placeholder. `Caveat`: visible warning. `Hooks`: post-exit work; launch with hooks cannot detach. `Play`: always set; platform records session, no module counter.

## Launch identity
`LaunchRequest.Identity`: `LaunchIdentity.Default` (ecosystem selection), `Named(id)` (explicit account/profile), `Anonymous` (none even if selected). `Offline` is separate flag; games with no offline mode ignore it. Account-aware game asks only at boundary. Use shared `IAccountLaunchWorkflow.LaunchAsync(request, AccountLaunchMaterialRequest(accountId, capability, parameters?, placeholders?), ct)` so in-process/guest share placeholder mapping: host acquires material, injects secret `LaunchSecretMaterial` placeholders at process boundary, returns only explicit non-secret visible facts, disposes lease. Guest declares capability in manifest `capabilities`, ensures account selected/authorized, maps each secret material name to distinct placeholder; direct guest broker material/token calls refused. In-process modules may also call `LaunchWorkflow.LaunchAsync(request, materials, ct)` with leased handles.

## Detached sessions and store handoffs
- Daemon launches detach by default; `rl launch --detach` asks same from CLI. Command returns once OS accepts process; durable session recorded under runtime `processes` dir; `rl session list|show|logs|stop` works from another process/after daemon restart. Launch with post-exit hooks cannot detach: explicit `--detach` refuses `launch.detach-hooks`; daemon keeps supervised so hooks run in order. Sidecar (netplay/emulator frontend) is durable process session, not task dying with CLI.
- Store-owned game does not implement `ILaunchable`; play command: (1) run shared launch gate `IGameLaunchGate` when content/update policy applies; (2) ask store to start (`steam://rungameid/<app>` or store CLI); (3) return `CommandExecution.ExternalHandoff` with result naming handoff; (4) no invented exit code/session duration. `ProcessOwnership.External` is for processes Rook does not supervise; status says `ExternalStore`, not `ManagesLaunch`. Never start Steam-owned executable directly (bypasses auth/DRM/updates/consent); use `SteamClient.LaunchAsync`/store command and return external handoff.

## External installs and imports
Do not hand-scan launcher paths; compose `Re.GameKit.Installs`: `IExternalInstallProvider.Discover(context)` returns neutral candidates for one launcher family (official, Flatpak, known launcher, explicit tree); `ExternalInstallDiscovery.Discover(providers, context)` removes duplicates, reports searched roots, isolates provider failure; `ILauncherImportSource.Read(context)` returns profiles another launcher owns, never writes. Providers read-only; game maps candidate to instance record and keeps game-specific path rules in one support type. Hytale is reference composition.

## Consent and verification
- Install needs network/write grants; launch `--allow-launch`; destruction `--yes`. Refusal is `LaunchRefusal(Code, Message, Next)` or typed `ProductError`; surface reads code + fixing command. Dry run returns same `Preview` as approved launch; do not call ecosystem twice to render argv. Failed mandatory update is only pre-launch block; content check failure is warning. `GameUpdateSettingKeys.Strict` turns failed mandatory check into block only for game declaring `RequiresCurrentVersion`.
- Plan test: steps/effects/roots/digests/refusal of escaping target. Apply test: journalled bytes/file modes/recoverable failed state. Launch test: preview equals started argv/env, process supervised, missing consent refuses before `StartAsync`. Detach test: process session survives command, `session stop` closes play session. Store handoff test: store command and no local process claimed. Crash test: interrupt between intent/outcome -> one typed recovery result.
