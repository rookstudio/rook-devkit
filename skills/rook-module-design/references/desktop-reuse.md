Status: current · Owner: rook-devkit · Read next: [Desktop UX checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist)

# Desktop reuse for module authors

Contract details: [Module surfaces](https://github.com/rookstudio/rook/blob/main/docs/module-surfaces.md),
[GUI contract](https://github.com/rookstudio/rook/blob/main/docs/gui-contract.md),
[ADR 0011](https://github.com/rookstudio/rook/blob/main/docs/adr/0011-module-surfaces.md),
[ADR 0012](https://github.com/rookstudio/rook/blob/main/docs/adr/0012-bundled-desktop-views.md),
[ADR 0013](https://github.com/rookstudio/rook/blob/main/docs/adr/0013-desktop-session-trust.md).
Review gate: [author review checklist](https://github.com/rookstudio/rook-devkit/blob/main/templates/review-checklist.md).

The shell owns the window, navigation and Back history, focus, input, consent, recovery, layout,
theme and operation feedback. A module supplies data, domain facts and only the interaction a data
contract cannot express. Do not branch host code on a game or module id/name: express differences
as declared data below.

## 1. Typed data surface and game layout first

- **Module screens and links are data.** Implement `IModuleSurfaceProvider.ReadAsync` returning
  `ModuleSurface` (`Version = 1`, qualified `Id`, `Title`, `Sections` of `SurfaceSection` and
  `SurfaceItem`, optional `Catalog` and `Mounts`), and register through
  `builder.Services.Find<IModuleSurfaceRegistry>()?.Register(provider)`. Mounts are `SurfaceMount`
  values with `SurfaceSlots` (`Sidebar`, `AppBar`, `Group`, `Game`, `GameTab`, `GameMenu`) and
  optional `SurfaceGlyph`, `SectionId`, `Title`, `Order` and `HiddenByDefault`. A `GameId` item
  opens the game workspace; `TargetId` scopes an item to one target; `GameTab`/`GameMenu` mounts
  require a section with a matching game item (and `TargetId` when target-specific). Omit a tab or
  menu mount when no item would match instead of shipping an empty route.
- **A game supplies its workspace layout and terms as data.** Set `GameCapabilities.Workspace` to
  `GameWorkspaceLayout(HomeTitle, TargetKind)` with `GameWorkspacePage` order (`Targets`, `Content`,
  `Extensions`, `Advanced`), `GameShelfStyle` (`Shelf`, `Catalog`), `GameEmblemStyle` (`Emblem`),
  `GameTargetGrouping` (`Groupings`), `SubtitleKeys`, `GameCreationField` (`CreateFields`) and
  `GameArchiveImport` (`Import`). Set the rest of `GameCapabilities` truthfully
  (`ContributesInstances`, `HasMods`, `ManagesInstall`, `CanLaunch`, `SupervisesProcess`,
  `ExternalStores`, `RequiresCurrentVersion`, `UsesAccounts`). The host renders the same target
  projection in Desktop and Play; it does not special-case game ids.
- **Game identity and art are data.** Use `GameBranding` (`Logo`, `Backdrop`, `Lettering`) with
  `GameLettering` hints (`Block`, `Ink`, `Speed`) and `ImageRef`; set `Branding`/`Image` on
  `GameStatus` and `SurfaceGame`. Never approximate a logo in code or ship a second wordmark when
  the game declares one.
- **Edits and live actions use the shared surface contracts.** Bounded edits are `SurfaceForm`
  (`Fields` as `SettingField`, optional `Submit`, provider-owned `Revision`, closed
  `SurfaceFormEffects` tokens `write`/`delete`/`network`/`process`) with
  `ISurfaceFormProvider.SubmitAsync(SurfaceFormRequest, ct)`. Private live actions are
  `ISurfaceExchangeProvider.Exchanges` and `ExchangeAsync(SurfaceExchangeRequest, ct)` returning
  `SurfaceExchangeResult`. Package offers use `SurfacePackage` with `ISurfacePackageInstaller` /
  `ISurfacePackageRemover`. The host validates shape, re-resolves stale revisions, shows review and
  requires consent; raw inputs and options are never persisted, logged or echoed in errors. Do not
  invent a second form, consent or install flow.
- **Catalog role is admission policy.** Only the admitted organizer (or a host-owned registration)
  declares `SurfaceCatalog`; ordinary screens return `Catalog = null` and link to existing game ids.

## 2. Native SDK only for specialized interaction

Add an optional Desktop project only when the data surface and game layout cannot express the
interaction. The backend stays the owner of placement and has no Desktop reference.

- **Interfaces:** implement `IDesktopSurface` (`SurfaceId`, `CanRender(ModuleSurface)`,
  `CreateView(DesktopSurfaceContext)`) against an existing `SurfaceId`. Return false from
  `CanRender` (and null from a custom placement or tab factory) for an unsupported snapshot so the
  data view stays available. Specialized seams are `IDesktopGameTab`
  (`CreateGameTab(context, mount, gameId, targetId)`), `IDesktopTargetCatalog` (`GameId`,
  `OpenCatalog(exchange)`), `IDesktopPlacements` (`CreatePlacement(SurfaceMount)`) and
  `IDesktopDestination` (`Screen`, `Open`, `IsCurrent`).
- **No App dependency:** reference `Rook.Desktop.Sdk`, `Respect.Avalonia.UI` and Avalonia (plus
  optional private UI libraries) with `DesktopRoot` from the [author template](https://github.com/rookstudio/rook/blob/main/apps/desktop/Examples/Sample.Shelf/Desktop/).
  Never reference `Rook.Desktop.App`, host view models, internal composition or a service locator.
  Keep host-owned SDK, Avalonia and Respect identities shared; no second plugin registry. Place
  `desktop.json` (`schemaVersion`, `surfaceId`, `entry`, `assembly`, `dependencies`) with the
  packaged files at archive root before signing; never bundle host copies. A separately installed
  native view needs session approval (ADR 0013), is not persisted and does not authorize form
  changes.
- **Scoped host actions:** use `DesktopSurfaceContext` instead of reaching the daemon or another
  provider directly: `RequestInstall`, `RequestRemove`, `RequestForm`, `ExchangeAsync`,
  `RefreshAsync`, `OpenGame`, `OpenGameAtTarget`, `OpenModules`, `OpenLibrary`. `Profiles` and
  `ReviewHost` are supplied only to trusted bundled views and are null for separately installed
  views. Release subscriptions when the view detaches; the shell owns view lifetime and session
  state.

## 3. Shared controls, theme and interaction

Check existing public controls before implementing a widget. `Respect.Avalonia.UI` is the base kit:
include `avares://Respect.Avalonia.UI/Theme.axaml` after `FluentTheme`; inherit tokens such as
`RespectAccentBrush`, surface/text/muted/border/hover tokens and radii; scope any local styles to
the view. Never replace global styles, hardcode a palette, intercept unrelated shortcuts or reach
into another module's tree.

- **Page structure:** `PageHeader` (leading title/content, trailing actions, adaptive reflow via
  `Breakpoint`), `PageToolbar` (leading tabs/navigation, trailing tools/search, divider) and
  `ActionRow`/`DetailCard` for actions and expandable details.
- **Page tabs vs scope:** `PageTab` (`Count`, `IsActive`, accent underline `SelectionMarker`) marks
  page navigation. Mutually exclusive scopes use the segmented style `Border.segments` +
  `Button.segment` with `.current` (filled `SelectionMarker`), not a `PageTab`. Both share placement
  identity, ordering, visibility and navigation; the same destination must not appear twice.
- **Search and dropdowns:** use `TextBox` with `Classes="search"` and `AutomationProperties.Name`
  (keep the host `/` or Ctrl/Cmd+F search hint where present); use Avalonia `ComboBox`, host
  `Flyout` or `DesktopMenu` for choices. Do not add a custom search widget or hand-drawn dropdown.
  `SurfaceForm` enum fields already render through host controls.
- **Menus vs dialogs:** secondary and context actions use `DesktopMenu.Show` / `TryShow` with
  `Group`, `Item` and `Label` or a host `Flyout`; consent, destructive confirmation, plan review
  and form/import review stay in host dialogs. Scoped surface actions go through
  `DesktopSurfaceContext.RequestForm` / `RequestInstall` / `RequestRemove` / `ExchangeAsync`;
  trusted bundled views may host module-authored review content through
  `IDesktopReviewHost.ShowReviewAsync` above the route and below host consent/prompt dialogs. Do
  not add a custom modal, second consent prompt, remembered grant or routine launch review.
- **Focus and input:** keep visible focus (`:focus-visible`), Escape/Back closes the current layer
  and returns focus, and keyboard/D-pad/controller navigation remains reachable (`PadKey` mapping
  is host-owned). Do not steal focus, trap the controller or replace navigation. Custom sidebar
  links bind `NavigationItem` to `IDesktopDestination` (`Open`, `IsCurrent`) instead of owning
  selection.
- **Navigation status:** publish sidebar activity through `IDesktopNavigationStatus` (`Badge`,
  `IsBusy`, `Changed` raised on changes) on the view or its data context. The host mirrors it onto
  the existing `NavigationItem` (`Badge`, `IsBusy`) only while that route is active and clears it
  on deactivation, detach or view replacement. Never add a page-bar indicator, an extra badge row
  or a shifting toolbar/bar for status, and do not add a second placement.
- **Glyphs, artwork and wordmarks:** data surfaces use `SurfaceGlyph` (`Name`, optional
  `Outline`/`Detail` on a 24-unit square with `M L H V Q C Z`, `Rotation`, `Lift`,
  `DetailRotation`) and `GameBranding`/`ImageRef`. Native views use `Glyph.Kind` for both
  built-ins (`GlyphKind.Search`) and module icons. Define a static property once, e.g.
  `public static GlyphKind Peak { get; } = GlyphKind.Create("M3 19L12 5L21 19Z", lift: 1);`
  and bind `Kind="{x:Static local:Icons.Peak}"`. No registration is needed. Use `GameArtwork` (`ArtworkSlot.Cover`,
  `Scene`, `Logo`, `Tile`, `TileLogo`) and `GameWordmark`. Do not redraw logos/wordmarks, replace
  fallback art or rely on color alone.
- **Motion:** reuse `RespectMotion` presets and `MotionTrack` for interactive values that can
  change mid-transition. Keep a track with its control and retarget it on input instead of
  starting a timer per click. See **Motion** and **Glyphs** in the standalone Respect gallery.
- **States to check:** light/dark, host accent, icon style/animation, reduced motion (host `motion`
  and `RespectGlyphMotion`; honor `Glyph.Animated`), narrow/wide reflow (`Breakpoint`), keyboard,
  pointer and controller. Use `Respect.Avalonia.UI.Gallery` for individual controls. For screens,
  run `ROOK_DEV_PROFILE="$(mktemp -d)" ./workspace/dev.sh` from the launcher checkout and open
  the affected route with the module loaded. Reuse the printed profile path to check restoration.

## 4. Game flows, content and operations

- **Usual launch is one click; consent remains.** The host applies an ordinary launch directly when
  `LaunchCommand` has no executable, subject-kind, server-address or server-port override and
  `Detach` is false, `LaunchPlanView.RequiredGrants` is exactly `[EffectKind.Process]`, every
  effect is `EffectKind.Read` or `EffectKind.Process` with exactly one `Process`, and every
  diagnostic is informational (`ApiSeverity.Info`). The direct path still submits
  `PlanApproval.Confirm(plan)` bound to the plan id and hash. Any other effect, extra process,
  warning/error diagnostic, server/detach/executable/subject override or enabled detailed review
  uses the host consent dialog. Keep ordinary `ILaunchable` launches free of extra effects,
  warnings or hooks; never add a module launch dialog, routine plan review or remembered consent.
- **Instance add is one in-page flow.** `GameWorkspaceLayout` declares `CreateFields` and
  `Import`; a specialized add experience implements `IDesktopTargetCatalog`:
  `OpenCatalog(exchange)` returns `DesktopTargetCatalog(Sources, Search, Create)` with optional
  `Choices`. `Sources(ct)` returns `ContentCatalog` entries (from `ContentProfile.Categories`),
  `Search(sourceId, query, gameVersion, ct)` returns `DesktopTargetHit(Id, Title, Summary,
  Downloads)`, and `Create(DesktopTargetRequest(Source, Project, Name, GameVersion, Release))`
  creates the target. `DesktopTargetHit.Id` is an opaque provider project id, never an archive
  URL; pass it unchanged as `Project`. Discovery is local; network and creation callbacks run
  only after a player gesture. Render sources once in-page (rail on wide, selector on narrow) with
  Back in the page header beside the tools; no wizard route, flat duplicate source list or second
  Back affordance.
- **Reuse the content manager.** Content comes only from `IContentGame` / `IContentApply` /
  `IContentEdit` / `IContentUpdate`. Expose `ContentProfile.Categories` (`ContentCategory`,
  `ContentCatalog`), search through `ContentQuery` returning `ContentPackage` (`Id`, `Name`,
  `Kind`, `Version`, `Dependencies` of `ContentPackageDependency`, `Facts`, `Badge`), plan through
  `ContentPlanRequest`/`ContentPlanCommand` -> `ContentPlanView`, and edit only what
  `ContentEditView` declares (`SetEnabledAsync`, `ReorderAsync`, `SortAsync`). Installed rows are
  `ContentEntry` (`Id`, `Kind`, `Dependencies`, `Facts`, `Order`, `Enabled`, `Pinned`); keep
  selection, dependency closure and installed state in the shared manager/plan, not a module
  copy. Use the provider project id as the stable `ContentEntry.Id`; when the local id differs,
  put the provider project id in `ContentEntry.Facts["catalogId"]`. Matching is by kind and
  project id, not display name or path. Never add a second content store, search, queue or install
  progress UI; surface conflicts from `ContentProfile.Conflicts` / `ContentPlanView.Conflicts`.
- **Operations use the existing board and typed commands.** Long work goes through
  `AddDaemonHandler` + `SubmitSpec`/`SubmitResolution` and `OperationProgress`, or typed API calls
  returning `OperationHandle<T>`. The host `OperationBoard` tracks `OperationRequest<TResult>` and
  `OperationSession` (`GameId`, `TargetId`, progress, prompts and logs through `State`, and typed
  outcome). `OperationSummary` carries `GameId`, `TargetId` and `ModuleId`. Send ids on every
  typed command: `LaunchCommand(GameId, TargetId, ...)`, `TargetSelectCommand(GameId, TargetId,
  ConsentGrant)`, `GameTargetCreateCommand(GameId, ...)`, `GameTargetDeleteCommand(GameId,
  TargetId, ConsentGrant)`, `CheckpointCreateCommand(GameId, TargetId, Reason, ConsentGrant)` and
  content commands with `GameId` plus `InstanceId` (the content profile id equals the target id).
  Native surface views use the scoped `DesktopSurfaceContext` delegates and `RefreshAsync` instead
  of starting their own operation tracker. Never add a custom dock, progress bar, toast queue or
  module-side operation list; use `IDesktopNavigationStatus.IsBusy` for sidebar activity and let
  the host render review, progress and outcomes.
- **Shared extraction needs two real consumers.** Check `Respect.Avalonia.UI` and
  `Rook.Desktop.Sdk` first; do not reimplement their controls. Promote a control or pattern to
  `Respect.Avalonia.UI` only after two real consumers need it, it can be named without a provider
  or game, and migration removes the duplicates. Optional styles/helpers may ship as a versioned
  UI library referenced at build time with no launcher entry point; no second plugin registry.
  Gallery previews the kit; Library, Play, Discover, Proton and Sharing are the current shared
  consumers. Keep game-specific visuals local and scoped.

## Review prompt

Before asking for review, answer the [author review checklist](https://github.com/rookstudio/rook-devkit/blob/main/templates/review-checklist.md)
and the canonical [Desktop UX checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist)
with paths, type names and the route and states checked in the running launcher.
