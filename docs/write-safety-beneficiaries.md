# Payee write safety

Paired checks for payee and bank-detail writes. The general contract is in [write safety](write-safety.md).

Payee writes (`beneficiaries create`, `update`, `activate`, `deactivate`, `bank-details set`, `bank-details update`) read the payee, send one request and read the state back with a separate GET.
`create` reads the new payee by the ID of the create response. A response without an ID returns exit 5 and the journal keeps no ID. List the payees before you try again.
`update` sends the whole record, because the server clears an omitted optional field. The CLI fills omitted fields from the read. A payee read that lacks a required field exits 8 `BENEFICIARY_FIELD_UNKNOWN`.
`bank-details set` reads the list of bank details and looks for a new entry with the requested values. `bank-details update` reads the entry by its ID and compares every field.
A missing field gives an unknown result and a different value a mismatch. Both return exit 5. The CLI never replays the request.

The CLI never shows a full IBAN or account number. Only the request body carries it.
The terminal, `--agent` output, the dry-run preview, the approval prompt, `--verbose` and the journal show the last four characters only.
The journal wrapper masks the request body. Masking tests fail when a full number appears in any of these outputs.
A change whose masked values look equal shows `(different number)`.

`beneficiaries verify` is a POST that sends a name and a number to the bank of the payee and creates a verification record. It moves no money.
It follows the guarded flow (dry-run, `--yes`, `--reason`, journal) because it is a POST with an external effect.
It has no readback. The result reports `verified=false` and `evidence=response`. An uncertain dispatch exits 5 and the CLI never repeats the check.
The CLI reads `verificationId`, `result.matchLevel`, `result.accountHolder` (the name that the bank holds, shown for `CLOSE_MATCH`), `result.resultDetails`, `status` and `activeUntil`.
The CLI masks the account number in the result too.

`verify` has a detail mode (`--payee` and `--detail`) so that a person can check a stored account without the full number, which every output masks.
The CLI reads the payee and its bank details (two GET requests), finds the detail by ID and builds the request: VOP for an `iban`, COP for an `accountNumber` with a `sortCode`.
The full number goes only into the POST body. The approval row, the preview, `--verbose`, the agent data, the error messages and the journal show `****` and the last four characters.
The journal target names the payee and the bank detail. The CLI exits before the POST when it cannot build the request:
mixing the two modes, a `--rail` that contradicts the detail, an unsupported detail or an invalid UUID exit 2, and an unknown detail ID exits 6 `BANK_DETAIL_NOT_FOUND`.
A successful result carries the hint to pass `verificationId` as `vopId` to `transfers create`.

## Server rules for bank details

Two server rules apply to `bank-details set` and `bank-details update`.

- **Inactive payee.** The server refuses bank details on an inactive payee (409 `INACTIVE_BENEFICIARY`).
  The CLI reads the payee first. When `active` is false, it exits 6 `BENEFICIARY_INACTIVE` with the next step (activate the payee first). It sends no write and writes no journal entry.
- **Duplicate account identifier.** The server allows an IBAN or account number once per currency among the active payees of the organization.
  The CLI cannot check this across the organization before it sends the write. The server answers 409 `DUPLICATE_ACCOUNT_IDENTIFIER`.
  The CLI reports every 409 as exit 6 `DOMAIN_REJECTED` and journals `rejected`. It never shows the response body.
  Check the bank details of the other payees with `bank-details list`, or find the payee that holds the account.

The CLI checks one more rule locally: it exits 6 `NO_CHANGE` when the same payee holds the account, country and currency already.
