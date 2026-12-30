# Write safety

The CLI requires explicit approval before a business mutation.
Interactive terminals show the target and planned changes, then accept only `y` or `yes`.
Agent and noninteractive writes also require a reason. Destructive commands can require a target or count confirmation.
Use command help for exact flags.

`--dry-run` sends no mutation. A preview can read current state.
Each planned mutation dispatches once. The CLI never automatically replays a write.
Composite commands can dispatch separate mutations: transfer creation can also submit its draft.
`cards requests create` is not composite. It sends one card request and never approves it.

## Evidence levels

- **Dispatch evidence:** the server returned a successful status. The CLI did not verify the resulting state.
- **Response evidence:** the response supplies identifiers or fields. Those values do not independently confirm persisted state.
- **Paired readback:** a separate read checks the requested state. The check covers only the fields that the operation compares.

A successful exit does not always establish paired readback. The following inherited exceptions remain explicit.

| Command or action | Current evidence | Limitation |
| --- | --- | --- |
| `teams create` | Dispatch evidence; mutation response available | No paired read of the created team. |
| `teams delete-many` | Dispatch evidence | No per-team absence check. A successful response does not prove every requested deletion. |

For the dispatch-only exceptions, `outcome=applied` and terminal `APPLIED · confirmed` indicate accepted dispatch only.
These commands report `verified=false`.
For every other write, `verified=true` means the write had no error and the paired readback matched.
Any other result reports `verified=false`.

Accounting evidence tests cover dimension creation and custom-field readback.
Team evidence tests characterize team creation and batch deletion.
These tests record existing behavior. They do not endorse the limitations as a future contract.

## Paired checks

Accounting readback checks dimension updates, complete deletion evidence, and custom-field values on the default accounting split.
`accounting dimensions create` reads the new ID from the create response.
It then lists the dimensions of the organization and compares the submitted fields of that ID.
Dimension reads follow at most 20 pages of 50 rows. A longer list leaves the result unknown.
A missing or non-string ID, an absent row, a mismatch, or an unreadable list returns exit 5.
The journal keeps the created ID. The CLI never posts again.

Team readback checks updates, membership, permissions, budgets, deactivation, and single-team deletion.
Member readback checks invitation and deactivation results.
The single-member operations (details, roles, email, resend, reactivate, phone reset request) read the target with `GET /api/members/{id}?organizationId=` before dispatch.
A target in another organization fails with exit 3 before dispatch. Details, roles, email and reactivate use a paired readback.
Resend and phone reset report `outcome=accepted`, `verified=false`, `evidence=dispatch`. Phone reset uses `PUT /api/members/{id}/mfa` and never claims a phone change.
Card writes (controls, limits, requests, properties, decisions, replacement, activation, termination and settings) are described in [card write safety](write-safety-cards.md).

Organization switch sends `POST /api/members/switch-to-org/{organizationId}` with no body.
The route has no read of the active organization. The readback refreshes the API session with the shared lock and reads the `organizationId` claim of the new access token.
A claim equal to the target is `verified=true` with a paired readback.
A different claim, an unreadable claim or a failed refresh returns exit 5 (`READBACK_MISMATCH` or `READBACK_UNKNOWN`). The readback refreshes at most twice.
A refresh error ends the readback.
A refreshed token for another member (a concurrent `auth login --switch-user`) is `READBACK_UNKNOWN`.
After a lost response or a 5xx, the CLI refreshes once and keeps exit 5. The stored token then shows the server state to `pliant whoami`.
A refresh that needs a login returns exit 5 with the code `REAUTH_REQUIRED`. The CLI never starts a login. The switch can have happened on the server.
The CLI checks the target membership before dispatch. A target without CLI access gives exit 3 `CLI_ACCESS_DISABLED` (a definite refusal, no refresh).
A target outside the memberships or with a deactivated membership returns exit 3. The active organization as target returns exit 6 `NO_CHANGE`.
Before `NO_CHANGE`, the CLI refreshes once: a fresh cached token can name an organization that another app switched away from.
The journal change row `activeOrganizationId` keeps the from and to IDs. Organization names stay out of the journal.

Payee and bank-detail writes (create, update, activation, bank details and payee verification) are described in [payee write safety](write-safety-beneficiaries.md).

## Exit codes for writes

| Exit | Meaning | Journal outcome |
| --- | --- | --- |
| 0 | Applied. `verified` states whether the readback matched. | `applied` |
| 2 | Invalid input or a local precondition failed. No request was sent. | none, except `REASON_REQUIRED`, `INVALID_REASON` and `REASON_TOO_LONG`: `approval_required` |
| 3 | Not authenticated or access denied. | `failed` when a request was planned |
| 4 | Approval is required: `--yes` or a confirmation is missing. A missing `--reason` exits 2 `REASON_REQUIRED` (row 2). | none |
| 5 | The outcome is uncertain. | `uncertain` |
| 6 | The server rejected the write (409, 422, or a known rejection code), or nothing would change (`NO_CHANGE`). The card state guard `INVALID_CARD_STATE` also returns 6. | `rejected` or none (`NO_CHANGE` and the activation and termination guards are not journaled) |
| 7 | A composite write is partly applied. `cards issue-new-member` returns `outcome=partial` when the card is rejected after the member was created. | per step |
| 8 | A local read or response check failed before a decision. | `failed` or none |

Exit 1 is not a write outcome. It is `NOT_FOUND` (HTTP 404) or `UNEXPECTED_ERROR`; see [agent output](agent-output.md#exit-codes).
A failure before the request leaves the process is a definite failure, not an uncertain one.
This covers a failed token refresh (`REAUTH_REQUIRED`), a lock wait timeout and a wrong token audience.
The CLI keeps the original exit code and journals `failed`.
After dispatch, a network error, a 3xx, a 429, a 5xx, a 401, an unreadable body, or a readback mismatch returns exit 5.
A 403 after dispatch returns exit 3 and journals `failed`. The server checks permission before it changes state.
The CLI never refreshes a token and resends a write.

Receipt upload uses the same classification as other writes.
The CLI opens the file once, checks it on the open handle, and uploads that handle.
A file that changes size during upload aborts the request with exit 5.

`transfers create --submit` checks local submit preconditions before the create request.
When the draft exists but the submit cannot run or fails, the command returns exit 7 with the draft ID.
`cards requests create` sends one write. It has no approval step and no partial result.
An unknown outcome of that write exits 5. Find the request with `pliant cards requests list --status all` and do not run `cards requests create` again.
Batch `transfers reject` is destructive and requires `--confirm-count`.
`cards controls set` returns exit 6 `NO_CHANGE` when the patch matches the current controls.
The current controls come only from the card-controls read.

## Transaction review

`transactions review approve`, `flag`, and `resolve` each send one bounded REST request for up to 50 unique transaction IDs.
The CLI never splits or retries a rejected or uncertain review request.
After a rejection or uncertain dispatch, it reads every target once and compares the requested review state; a successful response uses bounded verification. The recovery readback budget grows by ten seconds per target. The CLI never replays the PATCH.

`flag` and `resolve` require a nonblank review comment.
`flag` also requires `OUT_OF_POLICY` or `PRIVATE_EXPENSE`.
The CLI rejects known invalid review, export, reimbursement, and split transitions before dispatch.

For a real PRIVATE_EXPENSE write, use `--allow-private-expense`, `--confirm-count`, and a nonblank audit `--reason`; dry runs require none of these guards.
The terminal asks for a second consequence confirmation for a real write. The preview shows each target's current `privateExpenseStatus`.
Flagging can initiate reimbursement when backend configuration permits it.
Resolving records `REIMBURSED_OFFLINE`; it does not prove an external payment.

Readback checks `reviewStatus`, `reviewFlagReason`, and `reviewComment`.
Private review actions also check `privateExpenseStatus`.
A missing or mismatched field returns exit 5. An uncertain readback names the unresolved IDs. The journal redacts review comments.

## Receipt deletion and receipt-required state

`receipts delete` sends one REST DELETE for one receipt. It is destructive and needs `--confirm <receiptId>`.
Preflight reads the receipt and the active receipt list of its transaction. Another organization or an inactive receipt stops the command before dispatch.
The backend soft-deletes receipts, so `GET /api/receipts/{id}` can still return the record.
Readback therefore checks that the receipt is absent from the active transaction list. A present receipt or an unreadable list returns exit 5.

`receipts required set` sends one REST PATCH for 1 to 50 unique transaction IDs. The backend validates all targets and saves all or none.
More than one target needs `--confirm-count`. Duplicate IDs, another organization, disabled receipt upload, and `false` on a transaction with receipts fail before dispatch.
Readback reads `receiptNeeded` from every transaction. A missing or mismatched value returns exit 5.
The CLI never splits, retries, or resumes either request. The journal records IDs and field names, never file names or receipt content.

## Trust model

Agent approval is declared by the caller. `--yes --reason` records intent in the journal; it does not prove that a person approved.
Server-side permissions remain the authority for every write.

## Recovery

Exit 5 means the write outcome is uncertain. Inspect the target before considering another write.
Every exit 5 error carries a `check` field (agent JSON) or a `Check:` line (terminal) with the exact read command, for example `pliant cards get --card <id>`.
Card writes (lock, unlock, limit, controls set) also read the card once after a failed dispatch, over a new connection. The error then carries `observed` with the state that read saw.
`observed` is evidence only. The exit code stays 5, the journal outcome stays `uncertain`, and `verified` is never true.
The CLI never replays the write.
Read `pliant journal --agent` for local evidence. A missing journal entry does not prove that no mutation occurred.
Journal warnings do not cancel an already dispatched mutation.

Journal entries also record `actor` (member ID and organization ID from the stored session token claims, never a token or an email), `host` (`claudeCode` from `CLAUDECODE=1`) and `client` (the sanitized `PLIANT_CLIENT` label, see the README).
Journal entries record local approval provenance when a write attempt is recorded:
decision, source (`terminal`, `flag`, or `none`), and UTC timestamp.
Older entries remain readable and display approval provenance as `unknown`.
Create entries keep the created ID for applied and uncertain outcomes.
An append starts a new line when an earlier write left a partial line.
`pliant journal` reports skipped corrupt lines. An unreadable journal returns exit 8 `JOURNAL_UNREADABLE`.

Exit 7 means partial workflow results. Preserve coverage and warning information when reporting those results.
Cancellation before dispatch returns exit 130. An expired context before dispatch returns exit 8.
Cancellation after dispatch returns exit 5 because the write outcome remains uncertain.
Inspect the target state before repeating an uncertain write.

## Accounting setup and split replacement

See [write safety: accounting setup and split replacement](write-safety-accounting.md).

## Export status and split line edits

`export status set` sends one `POST /api/transactions/acc-entry-export` for 1 to 100 unique account entry IDs.
The target is `IN_EXPORT_QUEUE` or `NOT_EXPORTED`, as the MCP tool allows. The backend validates the whole batch before it changes anything. A failure after validation can leave some entries changed; the CLI then reads every entry and exits 5.
Preflight reads each entry with `GET /api/tx-export/account-entries/{id}`. Another organization, a missing status
(only TRANSACTION entries show `transactionInfo.exportStatus`), an `EXPORTED` or `EXPORTING` entry, a mix of entries that already have the target status,
and a status change that is not allowed fail with exit 2 before dispatch.
`NOT_EXPORTED` is allowed only from `IN_EXPORT_QUEUE`, and `IN_EXPORT_QUEUE` only from `NOT_EXPORTED` or `READY_FOR_EXPORT`.
An export in progress cannot change. Wait until the export finishes.
When every entry already has the target status, the command returns exit 6 `NO_CHANGE`.
More than one entry is a destructive write and needs `--confirm-count`.
Readback reads every entry again and compares `transactionInfo.exportStatus` with the target.
The export service updates entry status from events, so the readback retries for about 10 seconds (6 reads with backoff) before it reports a mismatch.
After a failed or rejected write, a read of the entries is evidence only: rows are marked `observed` or `unchanged`, never `verified`.
A failed read leaves the result unknown, a different status is a mismatch, and both return exit 5. The CLI never replays the request.
The journal keeps the entry IDs and never merchant text.

`accounting split-lines set` reads the split, changes one field of the line at `--index`, and sends the whole split once.
The field is `subcategoryId` or `vatRateId`. The CLI copies the coding and FX amounts of every other line from the read. The server recomputes settlement amounts from `fxAmount`, so the readback checks coding and FX amounts per line and the settlement total only as a sum.
If a second read before the write differs from the first, the command fails with exit 8 `SPLIT_CHANGED`.
An index without a line fails with exit 2 `INDEX_OUT_OF_RANGE` after the read and before the write.
A value equal to the stored value fails with exit 6 `NO_CHANGE`.
For a new subcategory the CLI sends no category for that line. The server derives it, so the readback skips the category of that one line.
Readback uses the `accounting split set` checks: row IDs, coding, FX amounts, and settlement totals. Other lines must match the read.
It needs `--confirm <transactionId>`, because the route replaces the whole collection.

`receipts upload-link` gives a link only when you can add a receipt to the transaction.
An exported transaction takes no receipt. A transaction in the export queue can be read-only for your role.
Otherwise the command prints no link and the reason `READ_ONLY`.

`accounting split set` and `accounting split-lines set` handle SELECT custom fields by the way the server stores them.
The read shows the current option value in `customFieldOptionValue`. The server saves `customFieldOptionValue` when it updates a row, and `value` when it creates one.
An unchanged SELECT field sends its stored `value` in `customFieldOptionValue`. A null stored value stays null.
An added or changed SELECT field sends the option value in both `value` and `customFieldOptionValue`.
The PUT response echoes the request items, so it proves nothing about SELECT values. The GET readback of the stored `value` is the check.

Transfer invoice upload and withdrawal are described in [transfer write safety](write-safety-transfers.md).
