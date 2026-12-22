# Module brief: {{NAME}}

For an extension module (a shared account/store/library provider or shared capability), not a
compiled game. A game uses `templates/game-brief.md`.

- Module id: `{{ID}}`
- Date: `{{DATE}}`

## 1. Level

- This is an extension because: ...
- Why it is not a platform change: ...
- Which existing module or consumer needs it: ...

## 2. Identity and surface

- Kind: `extension`
- Command group root (if any): ...
- Commands and payloads: ...
- Contributions: providers / share games / doctor probes / daemon kinds / registries
- Settings allowlist: ...
- Ordering: `after` / `afterOptional`

## 3. Seams

| Requirement | Existing seam | Why not a new one |
|---|---|---|
| | | |

- What does the module own?
- What does the platform own?
- What is explicitly out of scope?

## 4. Effects and secrets

- Network prefixes: ...
- Filesystem roots: ...
- Process starts: ...
- Secret source and resolution: ...
- Sandbox grants (nouns): state / cache / roots / origins / credentials / launchables / endpoints / exports (`sandbox.grants.json`; signed capability declaration for guest execution, not a module-selected mode or authority grant; official packages are accepted with or without it; nouns only, no wildcards, credential origins declared, not self-granted authority; host consent, admission and placement decide use. Publisher/third-party registry modules are guest-only by default; an explicit per-module unsandboxed grant is the dangerous exception outside `force-guest` (full launcher-user rights; backend/CLI/API/desktop UI; reviewed plan hash + confirmation, exact identity binding, no fallback); protected release members stay in-process and are not grant-eligible; guest placement is Linux x86-64 only; on platforms without a guest runtime, official add-ons resolve in-process under `official-guest` while publisher/third-party modules require a valid unsandboxed grant or refuse with `module.placement.guest-unavailable`)
- Guest seams needed: launch `Arguments` / `IExternalHandoff` / `ISelectedFileAccess` / `IImportStaging` / `IAccountLaunchWorkflow` (manifest-declared capability; host-injected placeholders; only explicitly non-secret visible facts) / `usage: "http"` credential grants (`header` + secret-looking declared `setting`, optional `prefix`; host-injected per origin/redirect hop; never guest-visible) / supported contributions (launch extensions, share, server-browser+join, netplay, attachments, vocabulary, fixed exports) / contract extension points (bounded strict JSON; legacy CLR extension points are in-process only, guests reject with `guest.legacy-extension-point`; ContractGen schema v2 accepts optional `extensionPoints` declarations and generates typed provider/client adapters with payload validation)
- Unsupported guest contribution families / gaps accepted: ... (including `usage: launch`/`tool` credential grants)
- Recovery owner for each effect: ...

## 5. Refusals

| Operation | Consent | Code | Next |
|---|---|---|---|
| | | | |

## 6. Tests

- [ ] Conformance (`ModuleKind.Extension`)
- [ ] Host journey: load, commands, one successful run, one refusal
- [ ] Provider/adapter acceptance with fakes
- [ ] Package verification under trust mode

## 7. Definition of done

- [ ] `tools/rook check . --tests --load` passes.
- [ ] `tools/rook dev . -- --json commands` loads the module in an isolated root.
- [ ] `tools/rook audit .` reports zero hard failures.

- [ ] Removing the module removes its commands/capability and leaves the platform usable.
- [ ] No game name in shared code.
- [ ] The owning gate ran after the last edit (command/result recorded).
