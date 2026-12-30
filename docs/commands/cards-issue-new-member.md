# Card for a new member

These commands belong to the `cards` group. See [cards](cards.md) for the other card commands and [write safety](../write-safety-cards.md).

## Issue a card for a new member

`pliant cards issue-new-member` creates one new cardholder and issues the first card in one request (`POST /api/cards`, MCP tool `issue_card_for_new_member`, Pro). It cannot be undone.
The input file holds the member and the card. The CLI reads `--input <file>`, or `-` for stdin. `--org <uuid>` fills `organizationId` when the file omits it. The default is the active organization.
A real run needs `--yes --reason` (agent) or an interactive approval. There is no `--confirm`.
Use `cards requests create` for a member that exists already.
The card limit must not exceed the issuance cap of 5000 in the card currency (exit 6 `LIMIT_ABOVE_CAP`, nothing is sent). `PLIANT_ISSUE_MAX_LIMIT` can lower the cap. This command issues a card without a separate approval, so the cap is built in. `cards requests create` and `cards request` only submit a request: they have no built-in cap, and `PLIANT_ISSUE_MAX_LIMIT` sets an optional cap for them.

`cardConfig` and `cardDesignId` come from `pliant cards configs list --active --config <cardConfig>`. A virtual card config needs `expiryPeriodMonths`. The config lists the allowed values in `expiryPeriodsInMonths`, for example 3, 6, 9, 12, 18, 24, 30 and 36.

Sample input for a STANDARD member (`standard.json`):

```json
{
  "cardConfig": "VIRTUAL_STANDARD",
  "cardDesignId": "<card-design-uuid>",
  "member": {
    "email": "ada@example.com",
    "firstName": "Ada",
    "lastName": "Lovelace",
    "languageCode": "en",
    "roles": ["CARDHOLDER"]
  },
  "limit": { "amount": "100.00", "currency": "EUR" },
  "transactionLimit": { "amount": "50.00", "currency": "EUR" },
  "limitRenewFrequency": "MONTHLY",
  "expiryPeriodMonths": 12
}
```

Sample input for a LIMITED member (`limited.json`). A LIMITED member needs exactly the role `GUEST` and a `phoneNumber` (`+` and 8 to 15 digits):

```json
{
  "cardConfig": "VIRTUAL_STANDARD",
  "cardDesignId": "<card-design-uuid>",
  "member": {
    "email": "guest@example.com",
    "firstName": "Gus",
    "lastName": "Guest",
    "languageCode": "en",
    "roles": ["GUEST"],
    "membershipType": "LIMITED",
    "phoneNumber": "+4915112345678"
  },
  "limit": { "amount": "100.00", "currency": "EUR" },
  "transactionLimit": { "amount": "50.00", "currency": "EUR" },
  "expiryPeriodMonths": 12
}
```

```sh
# Terminal: preview, then approve at the prompt
pliant cards issue-new-member --input standard.json --dry-run
pliant cards issue-new-member --input standard.json

# Agent: JSON output
pliant cards issue-new-member --input standard.json --dry-run --agent
pliant cards issue-new-member --input standard.json --yes --reason "Onboarding of a new hire" --agent
```

The input takes `cardConfig`, `cardDesignId`, `member`, `limit` and `transactionLimit`. Optional: `limitRenewFrequency`, `expiryPeriodMonths`, `cardName`, `purpose`, `teamId`, `projectId`, `maxTransactionCount`, `deliverTo`, `validFrom`, `validTo`, `validTimezone`, `customFirstName` and `customLastName`. Money uses decimal strings.
The member takes `email`, `firstName`, `lastName`, `languageCode` and `roles`. Optional: `membershipType` (`STANDARD` default, or `LIMITED`), `phoneNumber`, `title`, `teamIds`, `dateOfBirth`, `expiresAt`, `externalMemberId`, `locale`, `nationality`, `deliveryAddress` and `personalAddress`.
Any other field exits 2 and is never sent.

The server sets the creator and the source from your login. `creatorMemberId` and `source` in the input exit 2 `RESERVED_INPUT_FIELD`.
`customFirstName` and `customLastName` change the name on the card only. The member name stays the same. Set both or neither. Each must be nonblank with at most 50 characters.
The approval preview shows the custom name. The journal never records it. The server accepts a custom name only for card products that allow it.

Every check that fails locally exits 2 before any request, even before the member lookup: reserved keys, an invalid name pair, a LIMITED member without `GUEST` or without a phone number, and a bad limit.
Before it sends the write, the CLI reads the member list of the organization and compares each email, ignoring case. The list route filters by name, so the CLI reads the pages (25 rows, the largest page that the list accepts, at most 100 pages).
An email that exists stops the command with exit 6 `MEMBER_EXISTS` and names the member. A lookup that fails, or cannot finish, stops it with exit 8 and sends nothing.
The member list has no unique sort order, so pages can overlap and skip a member. The CLI tracks the member IDs of the scan. A row without an ID exits 8 `MEMBER_LOOKUP_UNREADABLE`.
A scan without a match counts as "not found" only when no member ID repeated and, when the list sends `totalCount`, the number of distinct IDs equals `totalCount`. Otherwise the command exits 8 `MEMBER_LOOKUP_INCONSISTENT` and sends nothing. Run it again. The dry run applies the same check.
Next the CLI reads the card configs of the organization (`pliant cards configs list`). The dry run does this too. All refusals exit 6 and send nothing:
- `CARD_CONFIG_NOT_FOUND`: the organization has no card config with this name.
- `CARD_CONFIG_NOT_ISSUABLE`: the card config has `canBeIssued` false.
- `EXPIRY_PERIOD_REQUIRED`: the card config is virtual and the input has no `expiryPeriodMonths`. The server rejects this with HTTP 400.
- `EXPIRY_PERIOD_NOT_ALLOWED`: `expiryPeriodMonths` is not in `expiryPeriodsInMonths` of the card config. The message lists the allowed values.
A physical card config needs no expiry. A config read that fails or is unreadable stops the command with the error of the read (for example exit 3) and sends nothing.

The lookup cannot see an account that exists only in another organization. The server then adds a membership to that account and keeps its profile. The preview carries this warning.

After the write the CLI reads the member (`GET /api/members/{id}`) and the card (`GET /api/cards/{id}`). It reports `verified=true` when the email, the roles, the membership type, the card holder and the card limit match.
The card can be pending. `cardStatus` shows the status as read, and `cardPending=true` means the card is not issued yet. Read it again later with `pliant cards get`.
When the card is rejected after the member was created, the command exits 7 `MEMBER_CREATED_CARD_REJECTED` with `outcome=partial` and the message "Member created, card rejected". The member exists without a card. Issue the card with `cards requests create` or `cards request`. Do not run the command again.
An HTTP 400 on the write exits 2 `BAD_REQUEST`. When the card service sends an `errorCode` of the form `^[A-Z][A-Z0-9_]{0,63}$`, the message shows it (for example `ILLEGAL_ARGUMENTS_PROVIDED`). The CLI never shows the server message, because it can hold personal data. The journal keeps `BAD_REQUEST` as the error code.
A 403 exits 3. A timeout or an unclear answer exits 5, and the CLI never sends the write again. The data shows `memberCreated` when a read found the member. Check with `pliant members get` and `pliant cards list`.
The journal keeps the IDs. It keeps no email, name, phone number, card name, purpose or custom name.
