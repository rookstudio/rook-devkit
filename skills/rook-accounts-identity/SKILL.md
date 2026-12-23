---
name: rook-accounts-identity
description: Implement Rook account providers, offline identities, account selection, session brokers and launch credentials. Use when a game needs login, a provider needs device-code or password flow, or a launch needs a token without leaking it.
---

# Accounts and identity

Rook owns accounts so games do not. A provider module logs in/refreshes; a game asks the provider-neutral broker for a capability. A game never references a provider module, stores a token, or switches on `Account.Provider`. Read `rook-module-design` first; this skill covers the account seam, not account UI.

## 1. Pick the shape

| Building | Interface | Registration |
|---|---|---|
| New identity provider (Microsoft, Ely.by, game OAuth) | `IAccountProvider` | `builder.AddAccountProvider(provider)` |
| Game consuming existing identity | `IAccountDirectory`, `IAccountSessionBroker` | resolve from services |
| Local name/UUID without credential | `IOfflineIdentities` | resolve from services |
| Game-specific account list (not global account) | module profile records + `GameStatus.SelectedIdentity` | no global provider |
| Account command | **Do not add one** | global `rl account` surface owns it |

Capabilities are open strings: `minecraft:java-session` (Microsoft/Xbox; Minecraft, Sunrise), `minecraft:elyby-session` (Ely.by; Minecraft), `steam:ticket` (no provider ships today; future Steam-backed games). No Steam account provider exists: a Steam-owned game must not acquire/store a Steam ticket; use `ExternalStore = "steam"` and let Steam own auth. If a future provider issues it, consume via `IAccountSessionBroker.AcquireMaterialAsync` + `AccountSessionLease`, never read the ticket. Ask for exactly what the game consumes: e.g. Sunrise asks only `minecraft:java-session`, so Ely.by is refused for online Sunrise instead of passed through as a Mojang session.

## 2. Provider
```csharp
public interface IAccountProvider
{
    string Id { get; }                       // stable: offline, microsoft, elyby, acme
    string DisplayName { get; }
    IReadOnlyCollection<string> Capabilities { get; }
    Task<AccountLoginResult> LoginAsync(AccountLoginRequest request, CancellationToken ct = default);
    Task<AccountLoginResult> RefreshAsync(Account account, AccountCredential current, CancellationToken ct = default);
}
```
`AccountLoginRequest` exposes `PresentChallenge(AccountChallenge, ct)` (device-code/browser), `Name` (offline hint), `AskCredentials(AccountCredentialRequest, ct)` (username/password), `AskSecret(label, hint, ct)` (TOTP/API key). Never read credential from env/argv/product setting; account module owns terminal/GUI prompt, provider only asks.

Login returns `new AccountLoginResult(new AccountDraft(ProviderAccountId: stableId, DisplayName: name, ProfileId: primaryProfile, Profiles: new Dictionary<string,string> { ["minecraft"] = uuid }, ExpiryUtc: expiry), new AccountCredential(accessToken, refreshToken))`. Refresh must return same provider profile; changed UUID/profile id refused `identity-mismatch`. Provider HTTP failures keep status + OAuth error description; timeout is `account.timeout`; caller cancellation stays cancellation.

`IAccountSessionProvider.CreateSessionAsync` returns `AccountSessionResult` values as `AccountSessionValue(name, value, Secret: true)` by default. Mark `Secret: false` only for safe public metadata a module may receive as visible launch fact; every token/ticket/credential stays `Secret: true` and is only injected as process-boundary placeholder. Provider is trusted startup code with scoped secret view; must not publish raw vault or another plugin's `SecretRef`.

## 3. Game consumer

### Status
- `GameCapabilities.UsesAccounts = true` only when game really consumes account.
- Publish `SelectedIdentity = new LauncherIdentityView(LauncherIdentityKinds.Account, account.Id, account.Username)` (or `Profile` for game-owned profile); keep `SelectedAccountId` for legacy.
- Use `IAccountDirectory.GetSelectedAsync("<consumer>")`; resolution: explicit consumer binding -> `default` binding -> none.
- Use `IAccountSessionBroker.Supports(account, capability)` for status fact ("online available"), not `AcquireAsync` in status. Instance may override account; game checks override against session capability.

### Launch
Ask only at boundary. In-process and guests share `IAccountLaunchWorkflow`/`AccountLaunchMaterials` (`Re.Application.Launching`):
```csharp
var launchRequest = new ApplicationLaunchRequest(new LaunchTarget("instance", "eco:acme"));
var materials = new AccountLaunchMaterialRequest(
    accountId: account.Id, capability: "acme:session",
    Placeholders: new Dictionary<string, string> { ["access-token"] = "${re_acme_token}" });
var result = await accountLaunchWorkflow.LaunchAsync(launchRequest, materials, ct);
```
Host resolves/authorizes account, acquires provider material, injects secret `LaunchSecretMaterial` placeholders at process boundary, returns `AccountLaunchResult(Launch, VisibleValues)`. Secret materials need distinct placeholders; provider material defaults `Secret: true`, provider marks `Secret: false` only for safe public metadata (username/UUID). Missing requested material/unmapped secret fails closed; lease disposed after success/refusal/preview/exception.

In a guest, use `IAccountLaunchWorkflow` from `builder.Services`; direct `IAccountSessionBroker.AcquireAsync`/`AcquireMaterialAsync`/`ReadAccessTokenAsync` refused and raw `LaunchSecretMaterial` cannot cross seam. Capability must be in manifest `capabilities`; account selected/authorized for guest; bounds: account id <=256, capability <=128, <=16 params <=1024 chars, <=32 distinct placeholders <=128 chars no whitespace/control; `AllowLaunch` still needs host one-shot dispatch consent. In-process modules may also use lower-level `broker.AcquireMaterialAsync` + `LaunchSecretMaterial`, but prefer shared adapter.

Temp session file (client cannot read env/secrets): write with `0600`, pass path as non-secret argument, delete on post-exit hook or next launch; never leave behind or put token in path.

HTTP auth to declared origin: do not put token in module code/config; declare `sandbox.grants.json` `credentials[]` with `usage: "http"`, required `header`, optional printable-ASCII `prefix` (e.g. `"Bearer "`), secret-looking host `setting` in manifest `settings` (e.g. `RL_ACME_TOKEN` supplied as `RL_*`/`RELIB_*` deployment env). Host resolves/injects per request/redirect hop only for matching granted origins, never exposes to guest, refuses guest same-name header. `usage: "launch"` injects declared secret-looking settings as `LaunchSecretMaterial` placeholders through approved launch workflows (merged with account material); `usage: "tool"` substitutes/censors at `process-session.start`; values never reach guest.

### Selection
`rl account use NAME --for <consumer>` writes only that consumer binding. Game must not write global binding, another game's binding or provider-specific record. `IOfflineIdentities` stores stable UUID per consumer in `Account.Profiles`; rename does not change it.

## 4. Offline identity
Offline is platform identity with no credential; account core stores name, each game derives local id: Minecraft v3 offline UUID from `OfflinePlayer:NAME`; Sunrise passes `SUNRISE_PLAYER_NAME`; new game uses `IOfflineIdentities.EnsureAsync(name, consumerId)` and stores returned UUID.
```csharp
Task<OfflineIdentity?> GetAsync(string accountId, CancellationToken ct = default);
Task<IReadOnlyList<OfflineIdentity>> ListAsync(string? consumerId = null, CancellationToken ct = default);
Task<OfflineIdentity> EnsureAsync(string name, string? uuid = null, string consumerId = "default", CancellationToken ct = default);
Task<OfflineIdentity> SelectAsync(string accountIdOrName, string consumerId = "default", CancellationToken ct = default);
Task DeleteAsync(string accountId, CancellationToken ct = default);
```
Do not re-derive UUID from display name or refresh offline identity.

## 5. Security checklist
- [ ] No token in `Facts`, product state, component JSON, argv, env literals, logs, journal or `--json`.
- [ ] Provider asks through `AccountLoginRequest`, never reads secret itself.
- [ ] Game uses `IAccountSessionBroker`/`IAccountLaunchWorkflow`, never casts to `AccountService`/repository.
- [ ] Guest launches use `IAccountLaunchWorkflow`, declare capability in manifest, map secret names to distinct placeholders, never get seeds in `VisibleValues`; no direct guest broker calls.
- [ ] Credential grants use `usage: "http"` (`header` + secret-looking declared setting, optional `prefix`) or `usage: "launch"`/`"tool"` (secret-looking setting + distinct bounded `placeholder`), never literal secret.
- [ ] Session disposed; temp file `0600` and removed.
- [ ] Headless/`--json` refuses interactive login with `account.interactive-required` before first network request; refresh never rebinds account to different provider profile; logs redact auth headers/tokens/session material.
- [ ] No provider module referenced by a game.

## 6. Tests
Use `TestAccounts`/module test host account stack: `var services = new ModuleServices(); var accounts = new TestAccounts(); accounts.ProvideTo(services);` (repository, directory, service, broker, registrar, providers).
1. Provider login: fake device-code challenge presented; draft has stable id/profile. 2. Refresh same profile passes; changed profile `identity-mismatch`. 3. Cancellation propagates; timeout is `account.timeout`. 4. Game selection: explicit `--for` beats default; none is typed refusal. 5. Capability mismatch (`elyby` vs Microsoft-only consumer) refused before launch. 6. Launch description has `SecretRef`/placeholder; resolved process has token; no token in journal/JSON/captured output. 7. Guest launch requires manifest capability, selected account, placeholders; missing mapping/provider failure fails closed; `VisibleValues` only `Secret: false`; lease disposed. 8. HTTP grant injects only for granted origin/redirect hop; guest same-name header refused; missing/overlapping fails closed. 9. Offline ensure/select/rename keeps UUID; delete removes binding.

## Anti-patterns and references
Game-owned account table/token file; provider reading `Environment.GetEnvironmentVariable`; game switching on `account.Provider`; implicit providers (providers are optional modules; game works without them via offline or typed capability refusal); account command in game module; refresh token in product component; acquiring a Steam ticket directly or storing store credential in `Facts`.
- `rook/docs/accounts.md`; `rook/src/Re.Module.Contracts/Accounts/` (records, provider contracts, offline identities); `rook/src/Re.Accounts/` (directory, broker, service, session materials); `rook/modules/Re.Module.Accounts/` (offline provider, store, `rl account`); shared providers `rook-modules/modules/Re.Module.Accounts.Microsoft/`, `Re.Module.Accounts.ElyBy/`; host-trusted game components `rook-games/games/hytale/modules/Re.Module.Hytale.Accounts/`, `rook-games/games/ss14/modules/Re.Module.SS14.Accounts/`.
