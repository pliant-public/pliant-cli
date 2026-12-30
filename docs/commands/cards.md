# Cards

## Card settings

Six card writes change a design, a team, a project, Click to Pay and additional limits. They use REST only.
`--source mcp` fails with exit 2 before any request. Every write reads the card first and shows before and after values.

```sh
pliant cards design set --card <card-uuid> --design <design-uuid> --dry-run
pliant cards design set --card <card-uuid> --design <design-uuid> --yes --reason "New brand design"
pliant cards team set --card <card-uuid> --team <team-uuid> --yes --reason "Cardholder moved teams"
pliant cards project set --card <card-uuid> --project <project-uuid> --yes --reason "Charge to project"
pliant cards click-to-pay enroll --card <card-uuid> --dry-run
pliant cards click-to-pay unenroll --card <card-uuid> --yes --reason "Card no longer in wallets"
pliant cards click-to-pay enroll --card <card-uuid> --agent --yes --reason "Enable wallet checkout"
```

`design`, `team` and `project` read the card back and compare the changed field.
`cards design set` works on a virtual card. The server overwrites the card name or the purpose, chosen by its single-use rule.
The CLI sends both current values and checks them again, so they stay the same. A rename between the read and the write is overwritten. A physical card exits 6 `CARD_MUST_BE_VIRTUAL`.
The CLI cannot clear a team or a project. The server checks that the cardholder is in the team and that the team or project belongs to the card organization.
A card that already has the requested value exits 6 `NO_CHANGE` before any write.

Click to Pay finishes later on the server (HTTP 202). The CLI reads `clickToPayInfo.status` up to six times, half a second apart.
Enroll is verified by `ENROLLED`. Unenroll is verified by `NOT_ENROLLED`. A status that has not changed yet exits 5 `READBACK_UNKNOWN`.
An enroll often ends with exit 5 while the enrollment is `PENDING`. This is expected. Do not resend. Read the card with `pliant cards get --card <card-uuid>` later. A second enroll exits 6 `CLICK_TO_PAY_PENDING`.
An enrolled card cannot enroll again, and a card that was never enrolled cannot unenroll (exit 6).

An additional limit request changes the additional limits of a card, such as a monthly cap for a spend scope.
The input holds the complete desired list. The server can apply the request at once or on approval. It then deletes every existing limit that the list omits, except the unscoped PER_TRANSACTION limit.
The dry run lists those limits. A real write that deletes any limit needs `--confirm-delete-limits <count>` with the exact number (exit 4 without it).
List each limit to keep with its `id` from `pliant cards additional-limits list --card <card-uuid>`.
`comment` is required (200 UTF-16 code units at most: an emoji counts as 2). The server stores it with the request. The journal does not keep it.

```sh
cat > additional.json <<'JSON'
{"cardId":"<card-uuid>","comment":"Raise the travel cap for November",
 "additionalLimits":[{"id":"<existing-limit-uuid>","limitRenewFrequency":"MONTHLY","limit":{"amount":"500.00","currency":"EUR"}},
                     {"limitRenewFrequency":"PER_TRANSACTION","limit":{"amount":"100.00","currency":"EUR"},"maxTransactionCount":5}]}
JSON
pliant cards additional-limits request --input additional.json --dry-run
pliant cards additional-limits request --input additional.json --yes --reason "Travel season"
echo '{"additionalLimits":[{"limitRenewFrequency":"WEEKLY","limit":{"amount":"50.00","currency":"EUR"}}]}' > weekly.json
pliant cards additional-limits request --card <card-uuid> --comment "Add a weekly cap" --input weekly.json --agent --dry-run   # --card and --comment fill keys that the file omits
```

The request ends as `PENDING` or `APPROVED`. Neither status proves that the card limits changed.
The readback checks the stored request: the card, the request ID, the status, the comment and the submitted limits.
The result says `card_limits: "not_verified"`. Read `pliant cards additional-limits list --card <card-uuid>` after approval.
A scalar `pliant cards limit-requests create` does not accept `additionalLimits`. It exits 2 `UNSUPPORTED_INPUT_FIELDS`.

## Card properties

Six card writes change one property each. They use the REST API only; `--source mcp` fails before authentication.
Each command reads the card first and shows before and after rows. It sends one request and never retries it.
Then it reads the card back. `verified=true` and `evidence=paired_readback` mean the readback matched.
A request that matches the current value exits 6 with `NO_CHANGE`.

```sh
pliant cards name set --card <card-uuid> --name "Travel card" --dry-run
pliant cards name set --card <card-uuid> --name "Travel card" --yes --reason "Clearer label"

pliant cards purpose set --card <card-uuid> --purpose "Team offsite" --dry-run   # single use cards only
pliant cards validity set --card <card-uuid> --from 2026-11-01 --to 2026-12-01 --timezone Europe/Berlin --dry-run

pliant cards custom-fields list --card <card-uuid>                            # field and option IDs
pliant cards custom-fields set --card <card-uuid> --field <field-uuid> --value "Q4 offsite" --dry-run
pliant cards custom-fields set --card <card-uuid> --field <field-uuid> --option <option-uuid> --yes --reason "Cost coding"

pliant cards copilots claim --card <card-uuid> --dry-run                      # you become the cardholder
pliant cards copilots set --card <card-uuid> --members <member-uuid>,<member-uuid> --teams <team-uuid> --dry-run
```

Agent run with the same flags:

```sh
pliant cards name set --card <card-uuid> --name "Travel card" --yes --reason "Clearer label" --agent
# {"operation":"cards name set","data":{"outcome":"applied","verified":true,"evidence":"paired_readback","before":{"cardName":"..."},"after":{"cardName":"Travel card"},"changes":[...],"warnings":[]}}
```

`--input <file>` takes the same fields as JSON: `cardId`, `cardName`, `purpose`, `validFrom`, `validTo`, `validTimezone`,
`transactionCustomFieldId`, `customFieldOptionId`, `defaultValueForCard`, `memberIds` and `teamIds`.
A flag never overrides an input property; a conflict exits 2.

- `cards validity set` replaces the whole window. The expiry date does not change. Without `--timezone` the CLI sends the current timezone of the card.
  The server defaults an omitted timezone to Europe/Amsterdam, so a card without a timezone gets a warning.
- `cards custom-fields set` uses the active organization of the token. `--org` selects another one. A card of another organization exits 3 before any write.
- `cards name set` works on a virtual card that is not single use. Single use means `cardType` VIRTUAL and `maxUsage` 1; the legacy `type` is ignored. A single use card exits 6 and points to `cards purpose set`, a physical card exits 6, a missing `cardType` or `maxUsage` exits 8. The name has at most 40 characters, the purpose 1 to 200.
- `cards copilots claim` is a takeover. You must be a copilot (a member copilot, or a member of a copilot team). You become the cardholder and the current cardholder becomes a copilot. It exits 6 `NO_CHANGE` only when you already are the cardholder. Readback checks that the card `memberId` is yours.
- `cards copilots set` replaces both complete sets. Members and teams that are not listed lose access.
  The preview shows the current and the new set. A list that you omit keeps its current IDs. `--members ""` clears the member set.
- The journal keeps field names and IDs, never the name, purpose or custom field text. It stores `--reason` as written.

## Request a card

`cards requests create` submits one card request for an existing member: `POST /api/cards/requests`. It sends one write.
It never approves the request. The organization approval policy decides it. The server can approve it at once (auto-approval).
The CLI checks the request with a separate read (`GET /api/cards/{cardId}/requests`). `PENDING` and `APPROVED` both match.
The CLI never waits for the card to become `ACTIVE`, because card issuance runs in the background. It never says the card is issued.

```sh
# card.json
# {"memberId":"<member-uuid>","cardConfig":"PLIANT_VIRTUAL","cardName":"Berlin trip","limit":{"amount":"100.00","currency":"EUR"},"transactionLimit":{"amount":"50.00","currency":"EUR"},"limitRenewFrequency":"MONTHLY","expiryPeriodMonths":12,"cardDesignId":"<card-design-uuid>"}
pliant cards requests create --input card.json --dry-run
pliant cards requests create --input card.json --confirm-limit 100.00 --yes --reason 'Travel card for the Berlin trip' --agent
```

Result in agent mode when the server answers `PENDING`:

```json
{"operation":"cards requests create","data":{"outcome":"applied","submitted":true,"cardId":"<card-uuid>","requestStatus":"PENDING","request":{"cardId":"<card-uuid>","cardRequestId":"<id>","requestStatus":"PENDING"},"changes":[{"field":"requestStatus","from":null,"to":"PENDING"}],"nextStep":"The request waits for a decision. ...","warnings":null}}
```

- `PENDING`: a person with approval rights finds the `approvalRequestId` with `pliant cards requests list`. Then they run `pliant cards requests approve --request <approvalRequestId>`. An organization without an approval policy decides the request in the web app.
- `APPROVED`: card issuance runs in the background. Check it with `pliant cards get --card <card-uuid>`.
- Both results exit 0. Exit 5 means the outcome of the one write is unknown. Do not run the command again.
- `cardDesignId` (a UUID) and `transactionLimit` are required, as in the MCP tool `request_card`. A missing field exits 2 `INVALID_INPUT` and sends nothing. Find `cardDesignId` with `pliant cards configs list --active --config <cardConfig>`. Without the flags the command lists every design, also inactive ones. Without `transactionLimit` the server answers 400 `TRANSACTION_LIMIT_OR_PER_TRANSACTION_ADDITIONAL_LIMIT_REQUIRED`. Without `cardDesignId` it answers 404.
- `expiryPeriodMonths` (a positive whole number, otherwise exit 2 `INVALID_INPUT`) is required for most virtual card configs. Travel and purchasing configs do not need it. The server decides. Without it the server answers 400 `INVALID_VALIDITY_PERIOD`. `cards request` applies the same check.
- A 400 or a 404 shows the card service `errorCode` when it has the shape `^[A-Z][A-Z0-9_]{0,63}$`. The exit code stays 2 for a 400 and 1 for a 404. The server message is never shown.
- Local checks run before the write: VIRTUAL configs only (`VIRTUAL_ONLY`), the optional `PLIANT_ISSUE_MAX_LIMIT` cap (`LIMIT_ABOVE_CAP`; no cap when unset, because the approval policy decides), the currency, `transactionLimit` not above `limit`, and a card name of at most 40 characters.
- A real run needs `--confirm-limit` with the exact limit amount, `--yes` and `--reason`.
- The dry run and the approval prompt show every field that the request sends: `memberId`, `cardConfig`, `cardName`, `limit`, `transactionLimit`, `limitRenewFrequency`, `expiryPeriodMonths`, `cardDesignId` and the organization. The agent dry run lists them in `data.request.body`, with money as decimal strings.

## Card request decisions

Card request reads and decisions use the approval policy routes. The legacy card ID route is removed.
`cards requests get`, `approve` and `reject` take `--request <approvalRequestId>`. They no longer take `--card` or `cardId`: exit 2 `CARD_ID_NOT_SUPPORTED`.
`cards requests list` shows `approvalRequestId` for each request. `cards requests cancel` still takes `--card`.
`cards requests list` cannot filter by card. `--card`, `--id` and `cardId` in `--input` exit 2 `CARD_FILTER_NOT_SUPPORTED`. Match `items[].cardId` before you approve or reject.

```sh
pliant cards requests list --agent                     # items[].approvalRequestId
pliant cards requests get --request <approval-uuid>
pliant cards requests approve --request <approval-uuid> --comment "Within budget" --dry-run   # the final step issues the card
pliant cards requests approve --request <approval-uuid> --comment "Within budget" --yes --reason "Checked with finance"
pliant cards requests reject --request <approval-uuid> --comment "Not needed" --yes --reason "Duplicate request" --agent
```

An approval policy can have several steps. After your approval the request can stay `PENDING`.
The readback then shows your approved step and the output warns that other steps remain. The CLI never reports `APPROVED` unless the read shows it.
These commands decide card requests only. A limit change request has an approvalRequestId too: the CLI exits 6 `NOT_A_CARD_REQUEST` and names `cards limit-requests approve`.
`cards requests approve` and `reject` decide the request through the organization approval policy.
- Steps exist and one is open: the CLI decides the request.
- Steps exist and none is open: exit 6 `NO_OPEN_APPROVAL_STEP`. The request is already decided.
- No steps, or `steps` is null: exit 8 `APPROVAL_STEPS_NOT_READY`, no write. The steps can appear a few seconds after the request: try again in a few seconds. An organization without an approval policy has no steps: use the Pliant web app.
The readback waits up to about 10 seconds and never resends.
A decision comment has 1 to 1200 characters, no control characters. The journal keeps only `comment_present`.

Limit change requests accept approved values that differ from the request. Omitted values default to the requested ones.
The dry run shows requested and approved values. The approved money must use the currency of the request.

```sh
echo '{"approvedLimit":{"amount":"500.00","currency":"EUR"},"approvedLimitRenewFrequency":"WEEKLY"}' > approve.json
pliant cards limit-requests approve --request <limit-request-uuid> --input approve.json --dry-run
pliant cards limit-requests approve --request <limit-request-uuid> --input approve.json --yes --reason "Reduced limit"
pliant cards limit-requests reject --request <limit-request-uuid> --comment "Too high" --yes --reason "Over policy"
```

Readback reads the request status, then the card. It compares the card limit, transaction limit, renew frequency and max transaction count with the approved values that were sent.
If the card read omits a field, the CLI verifies only the status for that value and says so.
`--comment` on `cards limit-requests reject` is sent for parity with the MCP tool, but the server does not store it. The preview and the result warn.

## Replace a card

`pliant cards replace` issues a new card and cannot be undone. A virtual card is terminated at once.
A physical card is terminated at once for `LOST`, `STOLEN` and `DETAILS_COMPROMISED`. For `DAMAGED`, `EXPIRING_SOON` and `OTHER` the server terminates it when the new card is activated, unless the old card already has a terminated status.
When the old card is terminated, its available limit goes to zero on the old card and a pending limit change request on it is cancelled.
An EXPIRED old card keeps the status EXPIRED. `--expiry-months` takes 3, 6, 9, 12, 18, 24, 30, 36 or 60 (virtual card only).
The replace route returns no fee, so the CLI shows none. `--reason` is the approval reason, so the replacement reason is `--replacement-reason`.
A real run needs `--yes --reason` and `--confirm <card uuid>`. The dry run prints the exact command.

```sh
# Terminal: preview the effects, then repeat the card ID to confirm
pliant cards replace --card <card-uuid> --replacement-reason STOLEN --expiry-months 12 --dry-run
pliant cards replace --card <card-uuid> --replacement-reason STOLEN --expiry-months 12 \
  --yes --reason "Card reported stolen" --confirm <card-uuid>

# Agent: JSON output, physical card (the old card is terminated when the new card is activated)
pliant cards replace --card <card-uuid> --replacement-reason DAMAGED --dry-run --agent
```

The CLI reads the old card before the write. It refuses (exit 6) a card that is replaced already, that is SINGLE_USE, that is not issued yet, or whose type does not accept the reason.
After the write it reads the old card and the new card. It reports `verified=true` only when the old card links to the new card, the status change matches and the new card exists.
Anything else exits 5. `replacementCardId` appears only when a 2xx write response named the card. Otherwise read `observed.oldCard.replacedByCardId`. Do not run the command again: check the cards with `pliant cards get`.
The result names the status of the new card as the server reports it. A physical card ships and shows `PENDING_ACTIVATION`.

Card activation and termination (`cards activate`, `cards terminate`): see [card activation and termination](cards-lifecycle.md).

Card access links (`cards access-links send`, `revoke`): see [card access links](cards-access-links.md).

A card for a new member (`cards issue-new-member`): see [card for a new member](cards-issue-new-member.md).
