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

Ask only at the boundary:

```csharp
var account = await directory.GetSelectedAsync("acme", ct);
if (account is null)
{
    // Return a typed refusal from the command; do not invent an account exception.
    return ProductCommandResult.Failed(new ProductError(
        "account.required",
        "Select an account first.",
        Next: "rl account use <name> --for acme"));
}

await using var lease = await broker.AcquireMaterialAsync(account, "acme:session", ct: ct);
var materials = lease.Materials
    .Select(m => new LaunchSecretMaterial(m.Provider, m.Source, m.Reference, m.Name,
        m.ExpiryUtc))
    .ToArray();

var result = await launchWorkflow.LaunchAsync(request, materials, ct);
```

`AccountSessionLease` owns derived values and disposes them. `LaunchSecretMaterial.Name` is the
placeholder the launch description's `Secrets`/`Environment` names. The token is resolved at the
process boundary, never in the plan.

For a game that needs a temp session file (a client that cannot read env/secrets), write the file
with `0600`, pass its path as a non-secret argument, and delete it on a post-exit hook or on the
next launch. Never leave it behind and never put the token in the path.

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
- [ ] The game uses `IAccountSessionBroker`, never casts to `AccountService` or a repository.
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
7. Offline: ensure/select/rename keeps the same UUID; delete removes the binding.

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
- `rook-modules/modules/Re.Module.Accounts.Microsoft/`, `Re.Module.Accounts.ElyBy/` - provider
  references.
