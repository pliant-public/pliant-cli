# Pliant CLI

The Pliant CLI is the `pliant` command. It reads and changes Pliant data from a terminal or from an agent.
It covers cards, receipts, accounting, teams, members and payee data.
Every write needs a dry run, an explicit approval and a reason.

This repository holds the release binaries, the checksums, the signature and the documentation.
It holds no source code.

## Supported platforms

- macOS 13 or later on Apple silicon (arm64).
- macOS 13 or later on Intel (x64).

The installer stops with a clear message on any other operating system or architecture.

## Install

Download the installer. Read it. Run it with Bash.

```sh
curl -fsSL https://raw.githubusercontent.com/pliant-public/pliant-cli/main/install.sh -o install.sh
bash install.sh
```

The installer picks the latest stable release for your Mac.
It checks the SHA-256 digest of the archive before it installs anything.
It writes `~/.local/bin/pliant` and keeps the active version and one previous version.
Add `~/.local/bin` to your `PATH` if the installer tells you to.

Set `PLIANT_VERSION=vX.Y.Z` to install a specific release:

```sh
PLIANT_VERSION=vX.Y.Z bash install.sh
```

Run `bash install.sh --uninstall` to remove the installation.
The uninstall keeps your session and journal data.

The installer works without a GitHub token.
If GitHub rate limits your network, set `GITHUB_TOKEN` to any token with read access to public repositories.

## Verify a release

Every release carries `SHA256SUMS` and `SHA256SUMS.sig`.
The signing key is `pliant-cli-signing-key.pem` in this repository.
The fingerprint of the signing key (SHA-256 of the DER public key) is:

```text
fd585284cb3ca6f007c87fe9f5b149972d81a42d44429bdec0ae4da643880a76
```

If the key in a release has another fingerprint, do not install it.
Follow [verify a release](docs/verify-release.md) to check the checksums and the signature by hand.

## First steps

```sh
pliant --help
pliant auth login        # the operator logs in; agents never start a login
pliant whoami
```

Agents call the CLI with `--agent` and read one JSON envelope.

## Documentation

- [Agent output contract](docs/agent-output.md)
- [Write safety](docs/write-safety.md)
- [Cards](docs/commands/cards.md)
- [Card activation and termination](docs/commands/cards-lifecycle.md)
- [Card access links](docs/commands/cards-access-links.md)
- [Issue a card to a new member](docs/commands/cards-issue-new-member.md)
- [Accounting and receipts](docs/commands/accounting-receipts.md)
- [Payees, bank details and payee checks](docs/commands/beneficiaries.md)
- [Member administration](docs/commands/members.md)
- [Organization](docs/commands/organization.md)
- [Verify a release](docs/verify-release.md)

## Protect your session from AI agents

An AI agent on the same Mac can read the session file unless its host blocks the session folder.
`skills install` can add the host's own deny rule for that folder:

```sh
pliant skills install pliant-cli --host claude --deny-session-read --dry-run
pliant skills install pliant-cli --host claude --deny-session-read
```

The dry run shows the exact file, rule and activation steps. Apply from an interactive terminal.
Close the host before you apply, and restart it after.

| Host | What the install changes | What you must turn on |
| --- | --- | --- |
| `claude` (Claude Code) | A Read deny under `permissions.deny` in `~/.claude/settings.json`. | Filesystem sandboxing, without read exceptions or unsandboxed retries. |
| `codex` (Codex CLI) | A profile in `~/.codex/pliant-session.config.toml`. | Start `codex --profile pliant-session`. |
| `antigravity` (Antigravity CLI) | A recursive `read_file` deny in `~/.gemini/antigravity-cli/settings.json`. | The default execution mode, the terminal sandbox and `proceed-in-sandbox`. |
| `grok` (Grok Build) | A named profile in `~/.grok/sandbox.toml`. | Start `grok --sandbox pliant-session`. |
| `copilot` (GitHub Copilot CLI) | A directory deny in `~/.copilot/settings.json`. | Sandboxing on, sandbox bypass off. |

Limits:

- The rule works only inside the host's sandbox. A shell that the host runs outside its sandbox can still read the folder.
- Inside the sandbox, the agent cannot use your Pliant session. Run session-backed `pliant` commands from your own terminal.
- Only the default session folder and the default user settings files are supported.
  Other setups stop with `UNSUPPORTED_SESSION_DENY_TARGET` or `SESSION_DENY_MANUAL_SETUP` (exit 2) before anything changes.
- `skills update` and `skills uninstall` keep the rule. To remove it, close the host and delete only the rule or profile that the install added.

## Deploy the CLI in your company

Follow these rules when your company gives the CLI to its employees.

1. Get the CLI from Pliant only. Install it from the releases in this repository.
   The installer checks the checksum and the signature.
   If you distribute the CLI internally, for example through device management or an internal software repository:
   - [Verify the release](docs/verify-release.md) first.
   - Distribute the unmodified binary.
   - Keep the `LICENCE` and `THIRD_PARTY_NOTICES` files with it.
2. Keep the CLI up to date. Pliant supports the latest release and may block outdated or vulnerable versions.
   Push updates through your normal software update process.
3. One person, one login. Each user signs in with their own Pliant account.
   Do not share logins. Do not create shared or service accounts for scripts or AI agents.
4. Protect the devices. Use company-managed devices with disk encryption, screen lock and endpoint protection.
   The CLI stores the session in `~/Library/Application Support/pliant-cli/session.json`.
   The CLI excludes the `~/Library/Application Support/pliant-cli/` directory from Time Machine backups.
   Do not copy, sync or back up this directory.
   If users run AI agents on the device, [protect the session from AI agents](#protect-your-session-from-ai-agents).
5. Give the least privilege. The CLI can do only what the user's Pliant role allows.
   Review roles regularly, especially for users who connect the CLI to scripts or AI tools.
6. Keep the journal clean. The CLI records each write in `~/Library/Application Support/pliant-cli/journal.prod.jsonl`.
   Keep write reasons short, with no personal data.
   Delete the local data when the user no longer needs it.
7. Off-board users completely. When someone leaves or returns a device:
   - Remove their Pliant access.
   - Run `pliant auth logout` on the device.
   - Delete `~/Library/Application Support/pliant-cli/`.
   - Ask Pliant support to revoke the user's CLI sessions. Deactivating a member does not always end their CLI session.

Report a suspected compromise or a vulnerability to security@getpliant.com.

## Support

Write to support@getpliant.com.
Include the output of `pliant --version` and the exit code.
