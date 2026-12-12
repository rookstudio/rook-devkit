# Status, commands and the fetch page

## How `rl status` builds a row

1. `IGameStatusRegistry.ListAsync` returns static contributions first, then dynamic providers in
   registration order. Providers are queried concurrently; a throwing provider is skipped and the
   other cards survive. The first card per id wins; conflicts are recorded.
2. Each `IGameStatus.InspectAsync` runs exactly once, concurrently. A thrown inspection becomes an
   unavailable row with `inspection failed: ...`; it does not fail the whole command.
3. Play stats attach from the platform ledger; a stats failure is null, never a failed row.
4. Rows are deduplicated by display name (a game module card beats an external-store card) and
   grouped into needs-attention, ready, passive store cards and a collapsed catalog.
5. `Next` resolution: typed `NextCommand` -> prose `Next` -> first undone step with a command ->
   last step with a command -> `ready`.

`rl overview` uses the same projection plus accounts, so the two cannot disagree.

## Projection to a surface

`LauncherGameView` carries the same fields as `GameStatus` plus stats. A surface binds to the view,
never to module types. `LauncherNextCommand.ToCommandLine()` prepends `rl`.

Keep the card stable across calls:

- `Id` is `eco:<root>` forever.
- `Targets` ids are stable and reused by content/saves/share/launch.
- `Facts` keys are machine tokens. `LauncherInstanceView.Facts` is per instance; top-level `Facts`
  is for account/engine/branch state.
- `InstallState` uses the shared vocabulary; `InstallEvidence` is local evidence, not a guess.

## Fetch page

A game status page uses one core layout: an optional emblem/art, sections of labelled facts and
the command that moves forward. The game supplies facts, not drawing code.

```csharp
var sections = new List<FetchSection>
{
    new("Acme",
    [
        ProductPresentation.Fact(FetchIcon.Installed, "Installed", installed ? "yes" : "no",
            installed ? Emphasis.Positive : Emphasis.Negative),
        ProductPresentation.Fact(FetchIcon.Version, "Version", version),
        ProductPresentation.Fact(FetchIcon.Loader, "Loader", "BepInEx 5.4.2305"),
    ]),
};

return new FetchProductResult(true, fields,
    ProductPresentation.Fetch(
        heading: $"{account} @ {instance}",
        emblem: new FetchEmblem("Acme", "acme"),
        sections,
        next: "rl acme play --allow-launch",
        art: AcmeLogo.Art),
    payload);
```

Rules:

- Use `FetchIcon` values; do not add a glyph language. Icons live in the Nerd Font private-use
  range; the label stays readable without the font.
- Facts are grouped by source (store, install, loader, account), not by aesthetics.
- One or two words per label; paths under home use `~/...`; counts are short.
- `--json` reads the flat `ResultField`s and typed payload. The fetch view is never serialized.
- Official games ship a real 32x32 logo via `FetchArt.FromPixels`; the generic emblem is the
  fallback, not a substitute. Do not draw a four-line approximate logo.
- Unstyled output converts solid art to shade blocks; never rely on color alone.

## Commands

Command id -> route:

```text
re.product/acme.status        -> rl acme status
re.product/acme.instance.list -> rl acme instance list
re.modules/module.registry.install -> rl module registry install
```

The first path word is the root. `ModuleConformance` rejects a command whose root no
`ModuleCommandGroup` declares (`command.root-undeclared`). Platform groups are concatenated before
module groups, so a platform path wins a collision; a module must not reuse another module's root.

Declaration fields:

```csharp
[Payload(typeof(AcmePlayView))]
[Command("re.product/acme.play",
    Summary = "Play Acme",
    Description = "Starts the selected instance through the supervised launch path.",
    Examples = new[] { "rl acme play", "rl acme play --allow-launch" },
    Execution = CommandExecution.LongRunning,
    Preflight = "re.product/acme.play.plan",
    Stability = Stability.Stable)]
```

- `Execution`: `Standard`, `ReadOnly`, `LongRunning`, `ExternalHandoff`. Routing metadata only.
- `Preflight`: id of a read-only command whose result is evidence for a consent flag. It is not an
  authorization.
- `[Payload(typeof(...))]`: stable typed payload; the catalog carries the type name, and a surface
  may switch on it or ignore it.
- `Visibility.Hidden`: routable when named, omitted from normal help/completion. Use for internal
  handoffs.
- `Stability`: `Experimental`, `Stable`, `Deprecated`. Mark experimental surfaces honestly.

## Consent

| Flag | Meaning | Typical declaration |
|---|---|---|
| `--yes` | confirm a local write/delete | `Effect = ParamEffect.Write \| ParamEffect.Delete` |
| `--allow-network` or `--allow-sources <prefix\|all>` | network read/download | `Effect = ParamEffect.Network` |
| `--allow-write` | durable write | `Effect = ParamEffect.Write` |
| `--allow-launch` | start a process | `Effect = ParamEffect.Process` |
| `--allow-download` | a game's download gate | `Effect = ParamEffect.Network` |

`ParamEffect` is presentation for the GUI; the handler must refuse. `Requires` maps to a Respect
dependency and is enforced before the handler runs:

```csharp
[Flag("--yes", Effect = ParamEffect.Write, Requires = ["--replace"])]
```

A standalone effect flag still needs an explicit `if (!input.AllowLaunch) return Refusal(...)`.

In `--json`, redirected output or a missing prompt bridge must never prompt; return the exact rerun
command in the refusal.

## Results

```csharp
ProductCommandResult.Success("Installed", "yes");
ProductCommandResult.Refusal("acme.not-installed", "Install the client first.")
    // Error.Code and .Message only; use Failed(ProductError) when a Next command is needed.
ProductCommandResult.Failed(new ProductError(
    "acme.not-installed", "Install the client first.",
    Next: "rl acme install --allow-network --allow-write"));
ProductCommandResult.Failed(new ProductError(
    "acme.download-failed", "The download failed.",
    Next: "rl acme install --allow-network --allow-write",
    Details: new Dictionary<string, string> { ["http"] = "503" }));
```

- Flat fields are the report; the payload is the typed shape; the fetch view is presentation.
- A refusal names the stable code. `Refusal(code, message)` has no `Next`; use
  `Failed(new ProductError(code, message, Next: ...))` when a fixing command must travel.
- `--json` emits one envelope: `status`, `exitCode`, `data` (`succeeded`, `fields`, `payload`,
  `payloadType`, `schemaVersion`, `error`) and root diagnostics. Progress is JSON lines on stderr
  when enabled.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Requested state is in place (including a declined launch that held the consent gate) |
| 1 | Failure or refusal that prevents the requested state |
| 2 | Command-line misuse or an unknown/bare group |

A game process exit code does not become the launcher's exit code; it is a failed launch (1).

## Help and completion

Help is generated from declarations (usage, examples, arguments, options, description, environment,
exit status). Completion is generated from the same declarations and parameter completers. A new
command appears in `rl <game> --help`, `rl commands` and completion without editing the CLI. If a
command is missing from help, it was not registered; `host.Commands` and conformance show the
registered set, not the source file.
