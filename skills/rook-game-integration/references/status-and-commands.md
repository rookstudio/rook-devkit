# Status, commands and the fetch page

## How `rl status` builds a row
1. `IGameStatusRegistry.ListAsync` returns static contributions first, then dynamic providers in registration order concurrently; throwing provider skipped (other cards survive); first card per id wins, conflicts recorded.
2. Each `IGameStatus.InspectAsync` runs once concurrently; thrown inspection becomes unavailable row `inspection failed: ...`, not command failure. Play stats attach from platform ledger; stats failure is null, never failed row.
3. Rows dedupe by display name (game module card beats external-store card), grouped into needs-attention, ready, passive store cards, collapsed catalog.
4. `Next` resolution: typed `NextCommand` -> prose `Next` -> first undone step with command -> last step with command -> `ready`. `rl overview` uses same projection plus accounts, so cannot disagree.

## Projection to a surface
`LauncherGameView` carries `GameStatus` fields + stats; surface binds to view, never module types; `LauncherNextCommand.ToCommandLine()` prepends `rl`. Keep card stable: `Id` is `eco:<root>` forever; `Targets` ids stable and reused by content/saves/share/launch; `Facts` keys machine tokens (`LauncherInstanceView.Facts` per instance, top-level `Facts` for account/engine/branch state); `InstallState` shared vocabulary; `InstallEvidence` local evidence, not guess.

## Fetch page
Game status page uses one core layout: optional emblem/art, sections of labelled facts, forward command. Game supplies facts, not drawing code.
```csharp
var sections = new List<FetchSection> {
    new("Acme", [
        ProductPresentation.Fact(FetchIcon.Installed, "Installed", installed ? "yes" : "no", installed ? Emphasis.Positive : Emphasis.Negative),
        ProductPresentation.Fact(FetchIcon.Version, "Version", version),
        ProductPresentation.Fact(FetchIcon.Loader, "Loader", "BepInEx 5.4.2305"),
    ]),
};
return new FetchProductResult(true, fields,
    ProductPresentation.Fetch(heading: $"{account} @ {instance}", emblem: new FetchEmblem("Acme", "acme"),
        sections, next: "rl acme play --allow-launch", art: AcmeLogo.Art), payload);
```
Use `FetchIcon` values; do not add glyph language (icons in Nerd Font private-use range; label readable without font). Group facts by source (store/install/loader/account), not aesthetics; labels one/two words; home paths `~/...`; counts short. `--json` reads flat `ResultField`s + typed payload; fetch view never serialized. Official games ship real 32x32 logo via `FetchArt.FromPixels`; generic emblem is fallback, not substitute; do not draw approximate logo. Unstyled output converts solid art to shade blocks; never rely on color alone.

## Commands
Id -> route: `re.product/acme.status -> rl acme status`, `re.product/acme.instance.list -> rl acme instance list`, `re.modules/module.registry.install -> rl module registry install`. First path word is root; conformance rejects undeclared root (`command.root-undeclared`). Platform groups concatenate before module groups, so platform path wins collision; module must not reuse another module's root.
```csharp
[Payload(typeof(AcmePlayView))]
[Command("re.product/acme.play", Summary = "Play Acme",
    Description = "Starts the selected instance through the supervised launch path.",
    Examples = new[] { "rl acme play", "rl acme play --allow-launch" },
    Execution = CommandExecution.LongRunning, Preflight = "re.product/acme.play.plan", Stability = Stability.Stable)]
```
`Execution`: `Standard`/`ReadOnly`/`LongRunning`/`ExternalHandoff` (routing metadata only). `Preflight`: id of read-only command whose result is evidence for a consent flag; not authorization. `[Payload(typeof(...))]`: stable typed payload; catalog carries type name; surface may switch/ignore. `Visibility.Hidden`: routable when named, omitted from normal help/completion (internal handoffs). `Stability`: `Experimental`/`Stable`/`Deprecated` (mark experimental honestly).

## Consent

| Flag | Meaning | Typical declaration |
|---|---|---|
| `--yes` | confirm local write/delete | `Effect = ParamEffect.Write \| ParamEffect.Delete` |
| `--allow-network`/`--allow-sources <prefix\|all>` | network read/download | `Effect = ParamEffect.Network` |
| `--allow-write` | durable write | `Effect = ParamEffect.Write` |
| `--allow-launch` | start process | `Effect = ParamEffect.Process` |
| `--allow-download` | game download gate | `Effect = ParamEffect.Network` |

`ParamEffect` is GUI presentation; handler must refuse. `Requires` maps to Respect dependency and is enforced before handler (`[Flag("--yes", Effect = ParamEffect.Write, Requires = ["--replace"])]`). Standalone effect flag still needs explicit `if (!input.AllowLaunch) return Refusal(...)`. In `--json`, redirected output/missing prompt bridge must never prompt; return exact rerun command in refusal.

## Results and exit codes
```csharp
ProductCommandResult.Success("Installed", "yes");
ProductCommandResult.Refusal("acme.not-installed", "Install the client first."); // no Next; use Failed when fixing command must travel
ProductCommandResult.Failed(new ProductError("acme.not-installed", "Install the client first.", Next: "rl acme install --allow-network --allow-write"));
ProductCommandResult.Failed(new ProductError("acme.download-failed", "The download failed.", Next: "rl acme install --allow-network --allow-write",
    Details: new Dictionary<string, string> { ["http"] = "503" }));
```
Flat fields are report; payload is typed shape; fetch view presentation. Refusal names stable code; `Refusal(code, message)` has no `Next`. `--json` emits one envelope: `status`, `exitCode`, `data` (`succeeded`, `fields`, `payload`, `payloadType`, `schemaVersion`, `error`) and root diagnostics; progress is JSON lines on stderr when enabled.
Exit codes: `0` requested state in place (including declined launch holding consent gate); `1` failure/refusal preventing requested state; `2` CLI misuse/unknown/bare group. Game process exit code is not launcher exit code; it is failed launch (`1`).

## Help and completion
Help/completion generated from declarations (usage, examples, arguments, options, description, environment, exit status; parameter completers). New command appears in `rl <game> --help`, `rl commands` and completion without editing CLI. If missing from help, it was not registered; `host.Commands`/conformance show registered set, not source file.
