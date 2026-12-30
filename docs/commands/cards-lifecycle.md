# Card activation and termination

These commands belong to the `cards` group. See [cards](cards.md) for the other card commands and [write safety](../write-safety-cards.md).

## Activate a card

`pliant cards activate` activates a card that waits for activation. It needs card administration rights.
A caller without them gets exit 3 and the card stays unchanged.
The route is `POST /api/cards/{cardId}/activate`. The optional access code goes in the request body. The CLI never prints it and never writes it to the journal.
Use `--input <file>` to pass the code without the shell history: `{"cardId":"<uuid>","accessCode":"<code>"}`.
If the card replaces another card, the server terminates the replaced card at the same time. That cannot be undone. The preview says so.

```sh
# Terminal: preview, then apply
pliant cards activate --card <card-uuid> --dry-run
pliant cards activate --card <card-uuid> --access-code <code> --yes --reason "Cardholder received the card"

# Agent: JSON output, access code from a file
pliant cards activate --card <card-uuid> --dry-run --agent
pliant cards activate --input activate.json --yes --reason "Cardholder received the card" --agent
```

The CLI reads the card before the write. The card status must have a valid transition to `ACTIVE`:
`PENDING_ISSUANCE`, `PENDING_ACTIVATION`, `LOCKED`, `LOCKED_PIN`, `LOCKED_CC_DATETIME`, `LOCKED_TX_COUNT` or `LOCKED_MISSING_INFO`.
An `ACTIVE` or `PENDING_VALIDITY` card exits 6 `NO_CHANGE`. Any other status exits 6 `CARD_STATE_NOT_ELIGIBLE`. Nothing is sent in both cases.
After the write the CLI reads the card again. It reports `verified=true` only when the status is `ACTIVE`.
A missing status, or any other status, exits 5. The server can lock a card right after the activation (for example `LOCKED_MISSING_INFO`). Read the card with `pliant cards get` and do not run the command again.
The server refuses a wrong access code with HTTP 400 `INVALID_ACCESS_CODE`. The CLI maps it to exit 6. The output never repeats the code.

## Terminate a card

`pliant cards terminate` terminates a card. It cannot be undone, and a terminated card cannot be used again.
The route is `POST /api/cards/{cardId}/terminate`. `--termination-reason` takes `LOST`, `STOLEN`, `DETAILS_COMPROMISED` or `OTHER`. `--reason` stays the approval reason.
`LOST` applies to physical and black cards only. The other reasons apply to every card type.
The new status is `TERMINATED_LOST` for `LOST`, `TERMINATED_STOLEN` for `STOLEN` and `DETAILS_COMPROMISED`, and `TERMINATED` for `OTHER`.
The available limit goes to zero (a benefit card moves it to its benefit replacement card). A pending limit change request on the card is cancelled.
The card service can also terminate the card at the card processor.
A real run needs `--yes --reason` and `--confirm <card uuid>`. The dry run prints the exact command.

```sh
# Terminal: preview the effects, then repeat the card ID to confirm
pliant cards terminate --card <card-uuid> --termination-reason LOST --dry-run
pliant cards terminate --card <card-uuid> --termination-reason LOST --comment "Lost on a trip" \
  --yes --reason "Cardholder reported the card lost" --confirm <card-uuid>

# Agent: JSON output
pliant cards terminate --card <card-uuid> --termination-reason STOLEN --dry-run --agent
pliant cards terminate --card <card-uuid> --termination-reason STOLEN \
  --yes --reason "Card reported stolen" --confirm <card-uuid> --agent
```

The CLI reads the card before the write. It refuses (exit 6) a card that is terminated or expired already (`CARD_ALREADY_TERMINATED`), a card that was never issued (`CARD_STATE_NOT_ELIGIBLE`) and a reason that does not fit the card type (`REASON_NOT_SUPPORTED_FOR_CARD_TYPE`).
The CLI cannot see whether a card is a platform fee card. The server refuses that card on this route (HTTP 400 `WRONG_CARD_ENDPOINT`, exit 6).
After the write the CLI reads the card again. It reports `verified=true` only when the status is the one that the reason gives. A missing or different status exits 5.
Do not run the command again after exit 5. Check the card with `pliant cards get --card <card-uuid>`.
The journal keeps the IDs, the reason enum and the status change. It never keeps the comment text or a card number. Output shows the last four digits only.
