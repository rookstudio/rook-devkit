---
name: rook-accounts-identity
description: Implement Rook account providers, offline identities, account selection, session brokers and launch credentials. Use when a game needs login, a provider needs device-code or password flow, or a launch needs a token without leaking it.
---

# Accounts and identity

Rook owns accounts so games do not. A provider module logs in and refreshes; a game asks the
provider-neutral broker for a capability. A game never references a provider module, stores a
token, or switches on `Account.Provider`.

Read `rook-module-design` first. This skill is for the account seam, not for account UI.

## 1. Pick the shape

| You are building | Interface | Registration |
|---|---|---|
| A new identity provider (Microsoft, Ely.by, a game's own OAuth) | `IAccountProvider` | `builder.AddAccountProvider(provider)` |
| A game that consumes an existing identity | `IAccountDirectory`, `IAccountSessionBroker` | resolve from services |
| A game that needs a local name/UUID with no credential | `IOfflineIdentities` | resolve from services |
| A game-specific account list that is not a global account | module-owned profile records + `GameStatus.SelectedIdentity` | no global provider |
| An account command | **Do not** add one | the global `rl account` surface owns it |

Capabilities are open strings. Shipping values:

| Capability | Issuer | Consumers |
|---|---|---|
| `minecraft:java-session` | Microsoft/Xbox | Minecraft, Sunrise |
| `minecraft:elyby-session` | Ely.by | Minecraft |
| `steam:ticket` | **no provider ships today** | future Steam-backed games |

There is no Steam account provider in the workspace. A Steam-owned game must not acquire or store a
Steam ticket: use `ExternalStore = "steam"` and let Steam own auth. If a future provider issues
`steam:ticket`, the game consumes it through `IAccountSessionBroker.AcquireMaterialAsync` and an
`AccountSessionLease`, never by reading the ticket itself.

A game asks for exactly what it can consume. Sunrise asks only `minecraft:java-session`, so an
Ely.by account is refused for online Sunrise instead of being passed through as a Mojang session.

## 2. Provider

```csharp
public interface IAccountProvider
{
    string Id { get; }                       // stable: offline, microsoft, elyby, acme
    string DisplayName { get; }
    IReadOnlyCollection<string> Capabilities { get; }
    Task<AccountLoginResult> LoginAsync(AccountLoginRequest request, CancellationToken ct = default);
    Task<AccountLoginResult> RefreshAsync(Account account, AccountCredential current,
        CancellationToken ct = default);
}
```

`AccountLoginRequest` exposes:

- `PresentChallenge(AccountChallenge, ct)` for device-code or browser flow;
- `Name` for an offline identity hint;
- `AskCredentials(AccountCredentialRequest, ct)` for a username/password flow;
- `AskSecret(label, hint, ct)` for one secret after a challenge (TOTP, API key).

Never read a credential from an environment variable, argv or a product setting. The account
module owns the terminal/GUI prompt; the provider only asks.

A login returns:

```csharp
new AccountLoginResult(
    new AccountDraft(
        ProviderAccountId: stableId,
        DisplayName: name,
        ProfileId: primaryProfile,
        Profiles: new Dictionary<string,string> { ["minecraft"] = uuid },
        ExpiryUtc: expiry),
    new AccountCredential(accessToken, refreshToken));
```

A refresh must return the same provider profile; a changed UUID/profile id is refused with
`identity-mismatch`. Provider HTTP failures keep their status and OAuth error description; a timeout
is `account.timeout`, caller cancellation stays cancellation.

`IAccountSessionProvider.CreateSessionAsync` returns `AccountSessionResult` values as
`AccountSessionValue(name, value, Secret: true)` by default. Mark `Secret: false` only for safe
public metadata a module may receive as a visible launch fact; every token, ticket and credential
stays `Secret: true` and is only injected as a process-boundary placeholder.

A provider is trusted startup code. It gets a scoped secret view; it must not publish the raw vault
or another plugin's `SecretRef`.

## 3. Game consumer

### Status

- Set `GameCapabilities.UsesAccounts = true` only when the game really consumes an account.
- Publish `SelectedIdentity = new LauncherIdentityView(LauncherIdentityKinds.Account, account.Id, account.Username)`
  (or `LauncherIdentityKinds.Profile` for a game-owned profile). Keep `SelectedAccountId` for legacy
  consumers.
- Use `IAccountDirectory.GetSelectedAsync("<consumer>")` for the binding. Resolution is explicit
  consumer binding -> `default` binding -> none.
- Use `IAccountSessionBroker.Supports(account, capability)` for a status fact ("online available"),
  not `AcquireAsync` in status.
- An instance may name an explicit account override. The game checks the override against the
  session capability.

### Launch

Ask only at the boundary. In-process modules and guests share the same game-neutral adapter
(`IAccountLaunchWorkflow` / `AccountLaunchMaterials` in `Re.Application.Launching`):

```csharp
var launchRequest = new ApplicationLaunchRequest(new LaunchTarget("instance", "eco:acme"));
var materials = new AccountLaunchMaterialRequest(
    accountId: account.Id,
    capability: "acme:session",
    Placeholders: new Dictionary<string, string>
    {
        ["access-token"] = "${re_acme_token}",
    });
var result = await accountLaunchWorkflow.LaunchAsync(launchRequest, materials, ct);
```

The host resolves/authorizes the account, acquires the provider material, injects secret
`LaunchSecretMaterial` placeholders at the process boundary, and returns
`AccountLaunchResult(Launch, VisibleValues)`. Secret materials must each map to a distinct
placeholder; provider material names default to `Secret: true`, and a provider must explicitly mark
`Secret: false` only for safe public profile metadata (for example username/UUID) that may appear in
`VisibleValues`. Missing requested material or an unmapped secret fails closed, and the lease is
disposed after success, refusal, preview or exception.

In a **guest module**, use `IAccountLaunchWorkflow` from `builder.Services`; direct
`IAccountSessionBroker.AcquireAsync`/`AcquireMaterialAsync`/`ReadAccessTokenAsync` calls are refused
and raw `LaunchSecretMaterial` arguments cannot cross the seam. The requested capability must be
declared in `module.json` `capabilities`; the account must be selected/authorized for the guest;
request bounds are account id <=256, capability <=128, up to 16 parameters <=1024 chars and up to
32 distinct placeholders <=128 chars with no whitespace/control; `AllowLaunch` still requires host
one-shot launch dispatch consent. In-process modules may also use the lower-level
`broker.AcquireMaterialAsync` + `LaunchSecretMaterial` path directly, but the shared adapter is the
one implementation to prefer.

For a game that needs a temp session file (a client that cannot read env/secrets), write the file
with `0600`, pass its path as a non-secret argument, and delete it on a post-exit hook or on the
next launch. Never leave it behind and never put the token in the path.

For HTTP authentication to a declared origin, do not put the token in module code or guest
configuration: declare a `sandbox.grants.json` `credentials[]` entry with `usage: "http"`, required
`header`, optional printable-ASCII `prefix` (for example `"Bearer "`), and a secret-looking host
`setting` declared in `module.json` `settings` (for example `RL_ACME_TOKEN`, supplied as an
`RL_*`/`RELIB_*` deployment environment value). The host resolves the value only host-side,
injects it per request/redirect hop for matching granted origins, never exposes it to the guest,
and refuses a guest-supplied same-name header. `usage: "launch"` grants inject declared
secret-looking settings as `LaunchSecretMaterial` placeholders through approved launch workflows
(merged with account material), and `usage: "tool"` grants substitute/censor placeholders at
`process-session.start`; values never reach the guest.

### Selection

`rl account use NAME --for <consumer>` writes only that consumer binding. A game must not write a
global binding, another game's binding or a provider-specific record. `IOfflineIdentities` stores
the stable UUID per consumer in `Account.Profiles`; a rename does not change it.

## 4. Offline identity

Offline is a platform identity with no credential. The account core stores the name; each game
derives its own local id:

- Minecraft derives the version-3 offline UUID from `OfflinePlayer:NAME`;
- Sunrise passes `SUNRISE_PLAYER_NAME`;
- a new game uses `IOfflineIdentities.EnsureAsync(name, consumerId)` and stores the returned UUID.

`IOfflineIdentities`:

```csharp
Task<OfflineIdentity?> GetAsync(string accountId, CancellationToken ct = default);
Task<IReadOnlyList<OfflineIdentity>> ListAsync(string? consumerId = null, CancellationToken ct = default);
Task<OfflineIdentity> EnsureAsync(string name, string? uuid = null,
    string consumerId = "default", CancellationToken ct = default);
Task<OfflineIdentity> SelectAsync(string accountIdOrName, string consumerId = "default",
    CancellationToken ct = default);
Task DeleteAsync(string accountId, CancellationToken ct = default);
```

Do not re-derive the UUID from a display name, and do not refresh an offline identity.

## 5. Security checklist

- [ ] No token in `Facts`, product state, component JSON, argv, environment literals, logs, journal
      or `--json`.
- [ ] The provider asks through `AccountLoginRequest`, never reads a secret itself.
- [ ] The game uses `IAccountSessionBroker`/`IAccountLaunchWorkflow`, never casts to
      `AccountService` or a repository.
- [ ] Guest launches use `IAccountLaunchWorkflow`, declare the capability in manifest
      `capabilities`, map secret material names to distinct placeholders, and never receive secret
      values in `VisibleValues`; direct guest broker material/token calls are not attempted.
- [ ] Credential grants use `usage: "http"` with `header` and a secret-looking declared host
      `setting` (optional `prefix`), or `usage: "launch"`/`"tool"` with a secret-looking declared
      host `setting` and distinct bounded `placeholder`; never a literal secret.
- [ ] The session is disposed; a temp file is `0600` and removed.
- [ ] A headless/`--json` run refuses an interactive login with `account.interactive-required`
      before the first network request.
- [ ] A provider refresh does not rebind an account to a different provider profile.
- [ ] Logs redact authorization headers, tokens and session material.
- [ ] No provider module is referenced by a game.

## 6. Tests

Use `TestAccounts` / the module test host's account stack:

```csharp
var services = new ModuleServices();
var accounts = new TestAccounts();
accounts.ProvideTo(services);       // repository, directory, service, broker, registrar, providers
```

Cases:

1. Provider login: fake device-code challenge, assert the challenge was presented and the draft has
   the stable id and profile.
2. Provider refresh: same profile passes; changed profile is `identity-mismatch`.
3. Provider cancellation vs timeout: cancellation propagates; timeout is `account.timeout`.
4. Game selection: explicit `--for` binding wins over default; no binding is a typed refusal.
5. Capability mismatch: an Ely.by account is refused for a Microsoft-only consumer before launch.
6. Launch: the approved description has a `SecretRef`/placeholder; the resolved process has the
   token; no token appears in the journal, JSON or captured output.
7. Guest launch: `IAccountLaunchWorkflow` requires manifest-declared capability, selected account
   and placeholders; a missing secret mapping or provider failure fails closed; `VisibleValues`
   contains only `Secret: false` facts; the material lease is disposed after success/refusal/failure.
8. HTTP credential grant: a declared secret-looking host setting is injected only for its granted
   origin/redirect hop, a guest-supplied same-name header is refused, and a missing required or
   overlapping binding fails closed.
9. Offline: ensure/select/rename keeps the same UUID; delete removes the binding.

## Anti-patterns

- A game-owned account table or token file.
- A provider that reads `Environment.GetEnvironmentVariable`.
- A game that switches on `account.Provider`.
- A provider installed implicitly: providers are optional modules and the game must work without
  them (offline, or a typed capability refusal).
- An account command in a game module; `rl account` is global.
- Storing a refresh token in a product component to avoid the broker.
- A game acquiring a Steam ticket directly, or putting any store credential in `Facts`.

## References

- `rook/docs/accounts.md`
- `rook/src/Re.Module.Contracts/Accounts/` - records, provider contracts, offline identities.
- `rook/src/Re.Accounts/` - directory, broker, service, session materials.
- `rook/modules/Re.Module.Accounts/` - offline provider, store, `rl account`.
- `rook-modules/modules/Re.Module.Accounts.Microsoft/`, `Re.Module.Accounts.ElyBy/` - shared
  provider references; game-specific Hytale/SS14 providers are host-trusted components under
  `rook-games/games/hytale/modules/Re.Module.Hytale.Accounts/` and
  `rook-games/games/ss14/modules/Re.Module.SS14.Accounts/`.
