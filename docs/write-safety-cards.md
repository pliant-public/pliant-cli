# Card write safety

Paired checks for card writes. The general contract is in [write safety](write-safety.md).

Card request creation (`cards requests create`, `POST /api/cards/requests`) sends one write and never approves the request.
The organization approval policy decides the request. The server can approve it at once, but never when a policy is active.
Readback reads the request (`GET /api/cards/{cardId}/requests`). `PENDING` and `APPROVED` match. Another status is exit 5 `READBACK_MISMATCH`. A missing status is `READBACK_UNKNOWN`.
The CLI never waits for the card status `ACTIVE`, because issuance runs in the background, and it never claims that the card is issued.
The output carries `requestStatus`, `cardId` and `nextStep`. `PENDING` points to `cards requests list` and `cards requests approve --request <approvalRequestId>`. `APPROVED` points to `cards get`.
`cardDesignId` and `transactionLimit` are required before any write (exit 2 `INVALID_INPUT`), as in the MCP tool `request_card`. `expiryPeriodMonths` passes through when supplied and must be a positive whole number (exit 2 `INVALID_INPUT`, also for `cards request`). The server decides if a config needs it (400 `INVALID_VALIDITY_PERIOD`).
An HTTP 400 exits 2 `BAD_REQUEST`. An HTTP 404 exits 1 `NOT_FOUND`. Both messages add the card service `errorCode` when it matches `^[A-Z][A-Z0-9_]{0,63}$`. The server message is never shown.
The journal has one entry for the POST. It never records a secret field.

Card controls and card requests use their operation-specific comparisons.
Limit-request readback compares the card, the request ID, the status (PENDING or APPROVED) and the submitted values.
A submitted value that the response omits leaves the result unknown.

Card properties cover `cards name set`, `cards purpose set`, `cards validity set`, `custom-fields set`, `copilots claim` and `copilots set`.
Each command reads the card before dispatch and sends one request. No route returns the new state, so the response never counts as verification.
Readback is a separate read: the card for name, purpose, validity and copilots, and the card custom field list for a custom field.
It compares only the fields that the write set. Copilot sets compare as sets of lowercase IDs. A claim checks that the card `memberId` is the signed-in member: the claim makes the caller the cardholder.
Dates compare by their `YYYY-MM-DD` part, and the timezone compares only when the request sent one.
A missing field, an absent assignment or a mismatch returns exit 5. `copilots set` on a card with null copilots fails before dispatch with exit 8 `COPILOTS_NOT_AVAILABLE` (card type not eligible, or no COPILOT feature). `copilots claim` only warns and continues. Malformed copilot sets fail with exit 8 `COPILOTS_UNREADABLE`.
A request that matches the current value returns exit 6 `NO_CHANGE`. The journal keeps field names and IDs, never name, purpose or custom field text.

Card request decisions (`cards requests approve` and `reject`) use `PUT /api/approval-execution-step/{approve|reject}` with the `approvalRequestId`.
The CLI reads the request with `GET /api/cards-with-requests/{approvalRequestId}` before and after the write. The response is an acknowledgement only.
Reject matches when the request is `REJECTED`. Approve matches when the request is `APPROVED`.
With several policy steps, approve also matches a `PENDING` request when the read shows a new approved step. The output then carries a warning and `stepApproved`.
A `PENDING` request without a new approved step returns exit 5. The CLI never claims `APPROVED` unless the read shows it.
The CLI refuses a limit change request on these routes (exit 6 `NOT_A_CARD_REQUEST`) and a request whose steps are all decided (exit 6 `NO_OPEN_APPROVAL_STEP`).
A request with no steps, or null steps, exits 8 `APPROVAL_STEPS_NOT_READY` and sends nothing: the steps can appear a few seconds after the request. The web app decides requests of an organization without a policy.
The decision readback runs up to 8 reads over about 10 seconds, because the decision can take a few seconds to show in the request read. It never sends the write again.
The journal keeps `comment_present`, never the comment text. The removed card ID route fails with exit 2 `CARD_ID_NOT_SUPPORTED`.
`cards limit-requests approve` sends the approved values. The request read has no approved fields, so the readback reads the request status and then the card.
It compares the card limit, transaction limit, renew frequency and max transaction count with the approved values that were sent, not the requested ones.
When the card read omits a field, the status matches and a warning names the values that the CLI could not confirm.

Card replacement (`cards replace`, `POST /api/cards/{cardId}/renew`) is destructive and needs `--confirm <card uuid>` beside `--yes --reason`.
The reason for the card service is `--replacement-reason`. The CLI reads the card first and refuses with exit 6 a card with `replacedByCardId`, a SINGLE_USE card or a virtual card with maxUsage 1, a card in a pre-issuance status and a reason that does not fit the card type.
The service terminates the old card at once for a virtual card and, on a physical card, for `LOST`, `STOLEN` and `DETAILS_COMPROMISED`. For the other physical reasons it terminates the old card when the new card is activated, unless the old card has a terminated status already. An old card with a terminated status (including EXPIRED) keeps its status, and the readback expects that status. A termination sets the available limit to zero on the old card (a benefit card moves it to its benefit replacement card) and cancels a pending limit change request. A virtual card needs `--expiry-months` from the creation set (3, 6, 9, 12, 18, 24, 30, 36, 60).
The write response names the new card. It never counts as verification. Readback is a separate read of the old card (link to the new card, and the terminated status when the route terminates it) and of the new card (it exists, it shows a status, it has the same member).
The CLI reports the new card status as read and never claims that the card is usable. A missing link, status, member ID or new card returns exit 5 with `observed`. `replacementCardId` appears only when a 2xx write response named the card. Otherwise the evidence is `observed.oldCard.replacedByCardId`. The CLI never sends the write again.
The card service refuses a replacement with HTTP 400 and an `errorCode` (for example `CARD_ALREADY_RENEWED`, `ILLEGAL_RENEW_REASON`, `CARD_ACCOUNT_NOT_ACTIVE`, `MEMBERSHIP_NOT_ACTIVE`). The CLI maps these to exit 6 with the same code and the journal outcome `rejected`.
The route returns no fee. The journal keeps the IDs, the enum reason and the status change, never a PAN.

Card activation and termination (`cards activate`, `POST /api/cards/{cardId}/activate`, and `cards terminate`, `POST /api/cards/{cardId}/terminate`) read the card, send one request and read the card again.
Both routes need card administration rights. A 403 returns exit 3 and journals `failed`. The card stays unchanged.
Activation needs a status with a transition to `ACTIVE`: `PENDING_ISSUANCE`, `PENDING_ACTIVATION` and the five `LOCKED` statuses. The server answers an `ACTIVE` or `PENDING_VALIDITY` card without a change, so the CLI refuses both with exit 6 `NO_CHANGE`.
Termination needs a status with a transition to a terminated status: `PENDING_REGISTRATION`, `PENDING_INFORMATION`, `PENDING_SANCTION_SCREEN`, `PENDING_ISSUANCE`, `PENDING_ACTIVATION`, `PENDING_VALIDITY`, `ACTIVE` and the five `LOCKED` statuses.
A card with a terminated status exits 6 `CARD_ALREADY_TERMINATED`. `LOST` needs a PHYSICAL or BLACK card (exit 6 `REASON_NOT_SUPPORTED_FOR_CARD_TYPE`).
Readback is a separate read of the card. It compares only the status: `ACTIVE` after an activation. After a termination it expects `TERMINATED_LOST` for `LOST`, `TERMINATED_STOLEN` for `STOLEN` and `DETAILS_COMPROMISED`, and `TERMINATED` for `OTHER`.
A missing status gives `READBACK_UNKNOWN` and a different status gives `READBACK_MISMATCH`. Both exit 5. The write response never counts as verification. The CLI never sends the write again.
`cards terminate` is destructive and needs `--confirm <card uuid>` beside `--yes --reason`. The server can also terminate the card at the card processor.
The server refuses with HTTP 400 and an `errorCode` (`ILLEGAL_STATUS_TRANSITION`, `INVALID_ACCESS_CODE`, `NULL_CARD_REF_NUM`, `WRONG_CARD_ENDPOINT`). The CLI maps these to exit 6 with the same code and the journal outcome `rejected`. The message never repeats the response body.
The card read has no platform fee flag, so the CLI cannot check it. The server refusal is the only check.
The access code goes in the request body only. The preview, the `--verbose` request, the agent output and the journal show `[REDACTED]` for it. The journal also redacts the termination comment. The agent data carries `commentPresent`.
No output shows more than the last four digits of the card number.

Card access links (`cards access-links send` and `revoke`) have no paired readback, because no route reads a link.
The evidence is the write response, so `verified` is `false` and `evidence` is `response`.
`send` posts one batch to `POST /api/access-links/batch` for 1 to 25 distinct cards. The CLI reads each card and its recipient before the write. The preview shows the card name, the last four digits and the recipient email.
With `--card` the recipient is the cardholder, named by member ID. With `--input` each entry of `links` can name `recipientMemberId` or `recipientEmail` (at most one), as the `mint_access_links` tool does. An entry with neither goes to the cardholder.
A `recipientMemberId` must name a member of the organization with an email, else exit 6 `RECIPIENT_MEMBER_NOT_FOUND` or `RECIPIENT_EMAIL_MISSING`. A `recipientEmail` is looked up among the members (case insensitive). The server member search matches names only, so the CLI reads the member list once per run (25 rows a page, at most 40 pages) and compares the addresses itself. A match is a member. No match is external, also when the list is longer than 40 pages. The recipient kind is `cardholder`, `member` or `external`.
The preview marks a recipient who is not the cardholder. It warns about each external address. If any recipient is external, the apply needs `--confirm <address>` for each external address next to `--yes --reason`. A missing or wrong confirm exits 4 `APPROVAL_REQUIRED`. Members need no confirm.
A card without a cardholder fails with exit 6 `CARD_HAS_NO_CARDHOLDER` only when its entry names no recipient.
The route queues the email to the member email, or to the given address. The journal replaces every `recipientEmail` in the request body with `[REDACTED]`. It keeps the recipient kind and the member ID.
A response must hold one valid result per card (`QUEUED` with a link ID, or `FAILED`). A missing or unclear result gives exit 5 `READBACK_MISMATCH` and the journal outcome `uncertain`.
The CLI keeps only the status, the link ID and the error code of each result. It drops the link, tokens and expiry before any output or journal write. The failure text comes from a fixed table, never from the service message.
Some cards queued and some failed: exit 7 `ACCESS_LINKS_PARTIAL`, journal outcome `applied` with exit code 7. Every card failed: exit 6 `ACCESS_LINKS_NOT_QUEUED`, journal outcome `rejected`. The journal keeps card IDs, link IDs, error codes, the recipient kind and the member ID, never emails, names or digits.
The service reports queued emails, not delivery. The CLI never says "sent" or "delivered". A new link replaces the older links of the card, so the preview says so.
`revoke` posts to `POST /api/access-links/{accessLinkId}/revoke` with no body. The response must name the same link, else exit 5. A 403 (unknown or not permitted link) exits 3.
A repeated revoke answers 200 as the first one does. The CLI reports `alreadyRevoked` only when `revokedAt` is more than one minute older than the request. It never treats a repeat as an error.

New cardholder issuance (`cards issue-new-member`, `POST /api/cards` with a `member` payload) creates one STANDARD or LIMITED member and issues one card.
Validation runs before any request: the reserved keys `creatorMemberId` and `source`, an invalid custom name pair (both nonblank, at most 50 characters each) and a LIMITED member without exactly `GUEST` or without a phone number exit 2.
The CLI omits `creatorMemberId` and `source`. The server derives the creator from authentication. Custom names change the card name only. The preview shows them and the journal never records them.
Before dispatch the CLI reads the member list of the organization and compares emails. The list route filters by name, not by email, so the CLI reads up to 100 pages of 25 rows.
An email that exists exits 6 `MEMBER_EXISTS` and points to `cards requests create`. A failed, unreadable or incomplete lookup exits 8 and sends nothing. The lookup cannot see an account that exists only in another organization.
The member list has no unique sort order, so pages can overlap and skip a member. The CLI tracks member IDs during the scan. A row without an ID exits 8 `MEMBER_LOOKUP_UNREADABLE`.
A scan without a match is trusted only when no ID repeated and the distinct count equals `totalCount` (when the list sends it). Otherwise it exits 8 `MEMBER_LOOKUP_INCONSISTENT` and sends nothing. Dry runs apply the same rule.
After the lookup the CLI reads the card configs (`cards configs list`), also in a dry run. An unknown config (`CARD_CONFIG_NOT_FOUND`), a config with `canBeIssued` false (`CARD_CONFIG_NOT_ISSUABLE`), and a virtual config without an allowed `expiryPeriodMonths` (`EXPIRY_PERIOD_REQUIRED`, `EXPIRY_PERIOD_NOT_ALLOWED`) exit 6 and send nothing. A failed config read stops the command with its own error.
An HTTP 400 on the write exits 2 `BAD_REQUEST`. The message adds the card service `errorCode` when it matches `^[A-Z][A-Z0-9_]{0,63}$`. The server message and the exception ID are never shown. The journal keeps `BAD_REQUEST`.
The write response (`cardId`, `memberId`, `status`) never counts as verification. Readback reads the member and the card. It compares the email, the roles, the membership type, the card holder and the card limit.
The card status is reported as read. A pending status (`PENDING_*`, `REQUESTED`, `REQUEST_APPROVED`) matches and sets `cardPending`. `ISSUE_FAILED`, `REQUEST_REJECTED` and `REQUEST_CANCELLED` are a mismatch.
A card rejected after the member was created exits 7 `MEMBER_CREATED_CARD_REJECTED` with `outcome=partial`. The CLI needs a definite failure answer (400, 409, 422) or a failed card status, and a member that a read found by email. A 403 stays exit 3.
A timeout, a 5xx or a readback mismatch exits 5. After a failed write the CLI runs one read for the member by email and shows `memberCreated`. It never sends the write again.
The journal keeps IDs, the card config, the limits and the roles. It keeps no email, name, phone number, card name, purpose or custom name.

Receipt attachment reads the transaction receipt evidence after upload.
Transfer readback checks the target ID and expected draft state or submitted fields.
`transfers approval-link` provides human approval links. It never approves or executes payments.

Readback compares values by meaning, not by bytes.
Money compares minor units and the upper-case currency. Accounting numbers compare as exact decimals, and ID lists compare as sets.
UUIDs are lowercased before comparison. Member emails compare without case.
Team membership readback needs both `members` and `managers` as arrays of rows with a valid `memberId`.
A missing, null or malformed list gives `READBACK_UNKNOWN` (exit 5). An explicit empty array is valid evidence.
`transfers update` lists fields that the read omits in `after.unverifiedFields`.

## Card settings

Card setting writes (`cards design set`, `cards team set`, `cards project set`, `click-to-pay enroll`, `click-to-pay unenroll`) read the card, send one request and read the card again.
Their routes return no new state, so the response never counts as evidence. A missing field in the card read leaves the result unknown (exit 5).
`cards design set` sends the current card name and the current purpose with the new design. The server overwrites one of them, chosen by its single-use rule, and ignores the other. The card type in the read can disagree with that rule, so the CLI keeps both.
The preview `before` shows both kept fields. The readback compares the design and both fields. A cleared name or purpose is a mismatch (exit 5).
The server has no version check. A rename between the read and the write is overwritten with the name that the CLI read.
Click to Pay is asynchronous. The readback matches only the final status. The old status and `PENDING` give `READBACK_UNKNOWN`. Any other status gives `READBACK_MISMATCH`.
An enroll often ends with exit 5 while the enrollment is `PENDING`. This is expected. The write was sent once. Do not resend. A later run shows `CLICK_TO_PAY_PENDING` (exit 6) until the enrollment ends.

The additional limit request sends `additionalLimits` and a required comment to `POST /api/cards/limit-change-requests`.
The readback reads the created request and compares the card, the request ID, the status (PENDING or APPROVED), the stored comment and every submitted limit.
A field that the read omits leaves the result unknown. `verified=true` proves the stored request. It never proves that the card limits changed, so the output carries `card_limits=not_verified`.
The server can apply the request at creation or on approval, whatever the status says. It then deletes every existing limit that the list omits, except the unscoped PER_TRANSACTION limit.
The preview lists the limits to delete. A real write that deletes any limit needs `--confirm-delete-limits <count>` with the exact number, or it exits 4.
The comment limit is 200 UTF-16 code units (Java `@Size`): an emoji counts as 2. A card read without `additionalLimits` fails closed with exit 8.
The journal keeps no comment and no card name or purpose. It keeps the request ID.
A scalar `cards limit-requests create` rejects `additionalLimits` (exit 2) because it sends and verifies no additional limits.
