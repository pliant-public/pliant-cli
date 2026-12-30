# Changelog

## v0.17.0

# Pliant CLI v0.17.0

This is the first public release of the Pliant CLI. The `pliant` command reads and changes Pliant data from a terminal or from an agent.
Every write needs a dry run, an explicit approval and a reason.

## Supported platforms

- macOS 13 or later on Apple silicon (arm64).
- macOS 13 or later on Intel (x64).

The installer stops with a clear message on any other operating system or architecture.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/pliant-public/pliant-cli/main/install.sh -o install.sh
bash install.sh
```

Read `install.sh` before you run it. The installer checks the SHA-256 digest and the signature of the archive before it installs anything.
It needs no GitHub token. To check a release by hand, follow `docs/verify-release.md`.

## What you can do

**Sign-in and local tools**
- `auth login`, `auth status`, `auth logout`. Only a person runs `auth login`. Agents never start a login.
- `profile show`, `profile list`, `profile use`, `whoami`, `schema`, `journal`.
- `skills list`, `skills show`, `skills install`, `skills update`, `skills uninstall`: install the Pliant agent skill.

**Transactions, receipts and spend**
- Read: `transactions list`, `get`, `counts`; `receipts list`, `get`, `inbox`, `inbox-address`, `matching-status`, `upload-link`, `pdf`, `thumbnail`, `scan`, `report`.
- Read: `spend analysis`, `merchants list`, `merchants spend-history`, `top spending-cards`, `organization financials`, `organization memberships`, `account-entries list`, `account-entries get`.
- Write: `transactions code`, `receipts attach`, `receipts required set`.

**Cards**
- Read: `cards list`, `get`, `audit`, `configs list`, `additional-limits list`, `controls get`, `requests list`, `requests get`, `limit-requests get`.
- Write: `cards lock`, `unlock`, `limit set`, `controls set`.
- Requests: `cards requests create`, `approve`, `reject`, `cancel`; `cards limit-requests create`, `approve`, `reject`, `cancel`.

**Accounting, export, members and teams (read only)**
- `accounting dimensions list`, `accounting split get`, `export entries list`, `export status-counts get`.
- `members list`, `members get`, `members available-for-issuance`, `teams list`, `teams get`.

Run `pliant <command> --help` for flags and examples. Other commands in the binary are not part of this release and are not supported yet.

## Protect your session from agents (macOS)

Your Pliant session is a file in `~/Library/Application Support/pliant-cli/`. An agent on the same Mac can read that file unless its host stops it.
`skills install` can add the host's own deny rule for that folder:

```bash
pliant skills install pliant-cli --host claude --deny-session-read --dry-run
pliant skills install pliant-cli --host claude --deny-session-read
```

The dry run shows the exact file, rule and activation steps. Apply from an interactive terminal. Close the host before you apply, and restart it after.

| Host | What the install changes | What you must turn on |
| --- | --- | --- |
| `claude` (Claude Code) | A Read deny under `permissions.deny` in `~/.claude/settings.json`. | Filesystem sandboxing, without read exceptions or unsandboxed retries. |
| `codex` (Codex CLI) | A new profile in `~/.codex/pliant-session.config.toml`. | Start `codex --profile pliant-session`. |
| `antigravity` (Antigravity CLI) | A recursive `read_file` deny in `~/.gemini/antigravity-cli/settings.json`. | The default execution mode, the terminal sandbox and `proceed-in-sandbox`. |
| `grok` (Grok Build) | A named profile in `~/.grok/sandbox.toml`. | Start `grok --sandbox pliant-session`. |
| `copilot` (GitHub Copilot CLI) | A directory deny in `~/.copilot/settings.json`. | Sandboxing on, sandbox bypass off. |

Limits:
- The rule works only inside the host's sandbox. A shell that the host runs outside its sandbox can still read the folder.
- Inside the sandbox, the agent can no longer use your Pliant session. Run session-backed `pliant` commands from your own terminal.
- Only the default session folder and the default user settings files are supported. Other setups stop with `UNSUPPORTED_SESSION_DENY_TARGET` or `SESSION_DENY_MANUAL_SETUP` (exit 2) before anything changes.
- `skills update` and `skills uninstall` keep the rule. To remove it, close the host and delete only the rule or profile that the install added.

## Known limits

- Writes: every write shows a dry run first. Run it again with `--yes --reason "<why>"` to apply it. The CLI never replays a write. If the result of a write is not certain, the CLI exits with code 5 and records the write in the local journal. Check the result in Pliant before you try again.
- `cards controls set` deletes the controls that you leave out. `cards limit set` replaces all limits.
- `cards limit-requests create` and `cards requests create` return PENDING or APPROVED. PENDING is not an applied limit or a new card. The approval policy of your organization decides the request.
- `cards audit` recommends changes. It does not make them.
- `receipts get` writes into an existing directory, PDF and JPEG only.
- `receipts inbox` and `export entries list` return one batch of results per call: up to 50 inbox items (20 by default) or up to 40 export entries. They do not fetch the rest automatically. The output tells you when more results exist. To get them, run the command again with the next `page` number in `--input`.
- `receipts scan` reads a bounded number of transactions. `receipts report` reads a saved scan.
- `spend analysis` covers at most 366 days. Money is never added across currencies.
- The CLI never approves or executes a payment.
- Results follow your Pliant permissions. An empty result can mean that the data is outside your access.
- Agent output: `--agent`, or a pipe, gives versioned JSON. A terminal gives readable text.

## Upgrade, roll back, uninstall

- Upgrade: run `bash install.sh` again. It installs the latest stable release.
- Install a specific release: `PLIANT_VERSION=vX.Y.Z bash install.sh`.
- Uninstall: `bash install.sh --uninstall`. The uninstall keeps your session and journal. To remove them too, delete `~/Library/Application Support/pliant-cli/`.

Pliant supports the latest release only.

## Licence

The CLI is licensed under the terms in `LICENCE`. Third-party licences are in `THIRD_PARTY_NOTICES`.
You may be asked to accept the licence when you sign in.

## Support and security

- Support: support@getpliant.com. Include the output of `pliant --version` and the exit code.
- Security: report a vulnerability or a suspected compromise to security@getpliant.com.
