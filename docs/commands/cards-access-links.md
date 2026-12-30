# Card access links

These commands belong to the `cards` group. See [cards](cards.md) for the other card commands and [write safety](../write-safety-cards.md).

## Card access links

`pliant cards access-links send` queues an email with a secure card link for each card. The recipient is the cardholder, or the member or email address that `--input` names for that card.
The recipient opens the link to view the card details or to add the card to a wallet.
The CLI never sees or shows the link. The service returns no link to the user, and delivery of the email is not confirmed. The output says "email queued", never "sent" or "delivered".
The card product sets the lifetime of the link. You cannot change it. A new link replaces the older links of the same card, so the older links stop working.
`pliant cards access-links revoke` ends one link and any session opened with it. A repeated revoke succeeds and changes nothing.
Both commands are guarded writes. A real run needs `--yes --reason`. They use REST only, so `--source mcp` exits 2 `CARD_SOURCE_UNAVAILABLE`.

```sh
# Terminal: preview the cards and the recipients, then queue the emails
pliant cards access-links send --card <card-uuid> --card <card-uuid-2> --dry-run
pliant cards access-links send --card <card-uuid> --card <card-uuid-2> --yes --reason "Cardholders need their card details"

# Choose the recipient per card. An external address needs --confirm with that address
pliant cards access-links send --input links.json --dry-run
pliant cards access-links send --input links.json --yes --reason "Contractor needs the card details" --confirm ada@example.com

# Agent: JSON output
pliant cards access-links send --card <card-uuid> --dry-run --agent
pliant cards access-links send --card <card-uuid> --yes --reason "Cardholder needs the card details" --agent

# Revoke a link. The ID is data.results[].accessLinkId of a send result
pliant cards access-links revoke --access-link <access-link-uuid> --dry-run
pliant cards access-links revoke --access-link <access-link-uuid> --yes --reason "Link went to the wrong person"
pliant cards access-links revoke --access-link <access-link-uuid> --yes --reason "Link was shared" --agent
```

`send` takes 1 to 25 distinct cards. 0 cards, more than 25 cards, a duplicate card or a value that is not a UUID exit 2 before any request.
The CLI reads each card and its recipient first. With `--card` the recipient is the cardholder. The route takes the member ID and queues the email to the member email.
With `--input <file>` each card can name its recipient: `{"links":[{"cardId":"<uuid>"},{"cardId":"<uuid>","recipientMemberId":"<uuid>"},{"cardId":"<uuid>","recipientEmail":"ada@example.com"}]}`. `--input` and `--card` exclude each other. An entry takes at most one recipient. An entry with none goes to the cardholder.
The recipient kind is `cardholder`, `member` or `external` (an address that no member of the organization has). The preview marks a recipient who is not the cardholder and warns about external addresses. An apply with an external recipient needs `--confirm <address>` for each one, else exit 4.
The preview names each card (name and last four digits only) and the email address of its recipient. A card without a cardholder and without an explicit recipient exits 6 `CARD_HAS_NO_CARDHOLDER`. A card of another organization exits 3.
The request is one batch. Each card gets its own result: `QUEUED` with `accessLinkId`, or `FAILED` with an `errorCode` and a fixed message.
The result never holds a link, a token or an expiry. If a response ever carries one, the CLI drops it before any output or journal write.

Exit codes of `send`:

- 0: every card is `QUEUED`.
- 7 `ACCESS_LINKS_PARTIAL`: some cards are `QUEUED` and some are `FAILED`. The output lists every card. Do not send again for the queued cards, because a new link replaces the older link.
- 6 `ACCESS_LINKS_NOT_QUEUED`: the service refused every card. The journal outcome is `rejected`.
- 5: a timeout, a network error or a response without a clear result for every card. The CLI never sends the batch again. The journal outcome is `uncertain`.
- 3: the caller has no permission.

`verified` is always `false` and `evidence` is `response`. No route reads a link back.
`revoke` reports `alreadyRevoked=true` (terminal: "ALREADY REVOKED") when the revocation time in the response is more than one minute older than the request. The route gives the same answer for a first and for a repeated revoke, so this is a heuristic. A repeated revoke exits 0.
An unknown or not permitted link ID exits 3, because the service answers 403 for both.
