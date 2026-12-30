# Accounting and receipts

## Export status and entries

`pliant export entries list` lists one page of exportable account entries (`list_export_account_entries`).
Filters go in `--input`: `exportStatus` (NOT_EXPORTED, IN_EXPORT_QUEUE, EXPORTING, EXPORTED), `fromDate`, `toDate`, `q`, `cardAccountId`, `subcategoryIds`, `page`, `limit` (1 to 40).
Entry IDs from this list feed `export status set`. Amounts are decimal strings per currency, never summed.

```sh
pliant export entries list --input filters.json          # {"exportStatus":"NOT_EXPORTED","limit":40}
pliant export entries list --agent
```

`pliant export status set` moves account entries into the export queue or takes them out of it.
It changes 1 to 100 entries in one request. The backend validates the whole batch before it changes anything. A failure after validation can leave some entries changed; the CLI then reads every entry and exits 5.
The preview reads each entry and lists its status before and after. More than one entry needs `--confirm-count`.
Entries that are already exported fail before the request. The readback reads every entry again.

```sh
pliant export status set --entry-ids <entry-a>,<entry-b> --status IN_EXPORT_QUEUE --dry-run
pliant export status set --entry-ids <entry-a>,<entry-b> --status IN_EXPORT_QUEUE --confirm-count 2 --yes --reason "month end"
pliant export status set --entry-ids <entry-a> --status NOT_EXPORTED --yes --reason "queued by mistake"
```

## Split line edits

`pliant accounting split-lines set` changes the subcategory or the VAT rate of one split line.
The CLI reads the current split and sends the coding and FX amounts of every other line unchanged.
An index without a line exits 2 before any write. Totals must still match the transaction amount.
For a new subcategory, the server sets the category of that line.

```sh
pliant accounting split-lines set --transaction <tx-uuid> --index 1 --subcategory <subcategory-uuid> --dry-run
pliant accounting split-lines set --transaction <tx-uuid> --index 1 --vat-rate <vat-rate-uuid> --confirm <tx-uuid> --yes --reason "wrong VAT rate"
pliant accounting split-lines set --transaction <tx-uuid> --index 0 --clear-vat-rate --confirm <tx-uuid> --yes --reason "no VAT"
```

## Receipt inbox address and upload link

`pliant receipts inbox-address` prints the receipt inbox email address of the active organization.
It differs from `receipts inbox`, which lists auto-matched receipts. The backend decides who may read the address.
The CLI never writes the address to the journal.

`pliant receipts upload-link` prints the web app link to upload a receipt for one transaction.
It prints no link and gives a reason instead: `UPLOAD_NOT_ENABLED`, `EXPORTED`, `READ_ONLY` (locked for this caller), `QUEUED_FOR_EXPORT` (queued, and the API sent no `readOnly`), or `NO_CALLER_IDENTITY`. A 403 gives exit 3 and no link.
The link is a plain web app path. It holds no token.

```sh
pliant receipts inbox-address
pliant receipts upload-link --transaction <tx-uuid> --agent
```
