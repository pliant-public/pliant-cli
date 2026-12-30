# Payees, bank details and payee checks

The `beneficiaries` group finds payees, changes them, changes their bank details and checks an account holder name with the bank.
Nothing in this group moves money. Transfer drafts stay in `pliant transfers`.
Every write follows the guarded flow: `--dry-run`, then `--yes --reason`. See [write safety](../write-safety.md).

## Read payees

```sh
pliant beneficiaries list --limit 1                              # active payees of the active organization
pliant beneficiaries list --country DE --type business --q acme  # filters; --active false lists deactivated payees
pliant beneficiaries list --page 1 --limit 100                   # 100 is the page size cap
pliant beneficiaries get --payee <beneficiary-uuid> --include-volume
pliant beneficiaries bank-details list --payee <beneficiary-uuid>
```

`list` shows `hasNextPage` and `totalCount`. Volume amounts are decimal strings, one entry per currency. The CLI never adds across currencies.
The CLI masks the IBAN or account number: only the last four characters show (`****3000`), in the terminal, in `--agent` output, in dry-run previews and in the journal.

## Change payees

```sh
pliant beneficiaries create --input payee.json --dry-run
pliant beneficiaries create --input payee.json --yes --reason "New supplier from contract 4711"
pliant beneficiaries update --payee <beneficiary-uuid> --input '{"displayName":"Acme Berlin"}' --yes --reason "Rename"
pliant beneficiaries deactivate --payee <beneficiary-uuid> --yes --reason "Contract ended"
pliant beneficiaries activate --payee <beneficiary-uuid> --yes --reason "Contract renewed"
```

`payee.json` needs `type` (`BUSINESS` or `INDIVIDUAL`), `legalName`, `street`, `postalCode`, `city` and `country`. `displayName`, `email` and `region` are optional.
After the readback, `create` shows the new payee `id` in the terminal and in `--agent` output (`data.after.id`). Use it as `--payee` in the next command.
The server replaces the whole record on an update. The CLI reads the payee first and sends the current value of every field that you omit.
A null value clears `displayName`, `email` or `region`. A change that matches the payee exits 6 `NO_CHANGE`.
Each write reads the payee back and compares the changed fields.

## Change bank details

```sh
cat > details.json <<'JSON'
{"bankCountry":"DE","bankAccountCurrency":"EUR",
 "accountDetail":{"bankName":"Example Bank","iban":"DE89370400440532013000","bic":"COBADEFF","accountHolderName":"Acme GmbH"}}
JSON
pliant beneficiaries bank-details set --payee <beneficiary-uuid> --input details.json --dry-run
pliant beneficiaries bank-details set --payee <beneficiary-uuid> --input details.json --yes --reason "Invoice 4711 bank letter"
pliant beneficiaries bank-details update --payee <beneficiary-uuid> --detail <detail-uuid> --input details.json --dry-run
```

Give `iban` with `bic`, or `accountNumber` with `sortCode` (GBP) or `routingNumber` (USD). `accountHolderName` has at most 35 characters.
Find `<detail-uuid>` with `bank-details list`. A change replaces the whole detail.
Two server rules apply:

- The payee must be active. An inactive payee exits 6 `BENEFICIARY_INACTIVE` before any write. Run `pliant beneficiaries activate --payee <beneficiary-uuid>` first.
- An IBAN or account number can belong to one active payee of the organization per currency. When another payee holds it, the server answers 409 `DUPLICATE_ACCOUNT_IDENTIFIER`. The CLI reports it as exit 6 `DOMAIN_REJECTED`.

The preview names the payee and shows masked before and after values. A change redirects every future transfer that uses the details,
so confirm the new details with the payee through a channel that you already trust. The server refuses a member without the bank detail permission, and nothing changes.

## Check an account holder

There are two input modes. Do not mix them: that exits 2.

**Detail mode** checks a stored bank detail. Every CLI output masks the account number, so you cannot copy it. In this mode the CLI reads the bank details of the payee, takes the holder and the full number from the detail you name, and sends them in the request body only.

```sh
pliant beneficiaries bank-details list --payee <beneficiary-uuid>                  # find <detail-uuid>
pliant beneficiaries verify --payee <beneficiary-uuid> --detail <detail-uuid> --dry-run
pliant beneficiaries verify --payee <beneficiary-uuid> --detail <detail-uuid> --yes --reason "Before the first transfer"
```

An IBAN gives a VOP check. A UK account number with a sort code gives a COP check. `--holder-type business|individual` sets the COP holder type and defaults to the payee type.
`--rail` is optional. When it contradicts the detail, the command exits 2. Any other detail (for example a US routing number) exits 2.
An unknown `--detail` exits 6 `BANK_DETAIL_NOT_FOUND`, and an empty or invalid UUID exits 2. Both stop before the POST.
The output names the payee and the masked number. It prints the `verificationId` with the hint "Pass it as vopId to `pliant transfers create`."

**Explicit mode** takes the values yourself:

```sh
pliant beneficiaries verify --rail vop --holder "Acme GmbH" --account-number DE89370400440532013000 --dry-run
pliant beneficiaries verify --rail vop --holder "Acme GmbH" --account-number DE89370400440532013000 --yes --reason "Before the first transfer"
pliant beneficiaries verify --rail cop --holder "Acme Ltd" --account-number 12345678 --sort-code 123456 --holder-type business --country GB --yes --reason "UK supplier check"
```

### Chain: verify, then `vopId`, then a transfer draft

Some organizations need a VoP ID on every transfer draft (the server answers 400 `VOP_ID_REQUIRED` without it).

```sh
pliant beneficiaries verify --payee <beneficiary-uuid> --detail <detail-uuid> --yes --reason "Check before the draft" --agent
# data.result.verificationId is the value for vopId
echo '{"beneficiaryId":"<beneficiary-uuid>","beneficiaryPaymentDetailId":"<detail-uuid>","transferAmount":{"amount":"120.00","currency":"EUR"},"vopId":"<verification-id>"}' > draft.json
pliant transfers create --input draft.json --dry-run
```

The verification expires (`activeUntil`). Create the draft before it does.

`verify` sends the name and the number to the bank of the payee (VOP for an IBAN, COP for a UK account). It moves no money and changes no bank details.
It is a POST that creates a verification record, so it runs through the guarded flow like a write.
The result shows the `verificationId`, the match level, the status, the expiry (`activeUntil`) and, on a close match, the name that the bank holds. It has no readback (`verified=false`, `evidence=response`).
Pass the `verificationId` as `vopId` in the input of `pliant transfers create` or `pliant transfers update`.
