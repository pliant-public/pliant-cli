# Member administration

Six single-member writes use the REST API only. `--source mcp` fails before authentication.
Each command reads the member in the stated organization first. A target in another organization is rejected.
Input files hold `memberId` and `organizationId` (or pass `--org`). Unknown fields fail with exit 2.

```sh
echo '{"memberId":"<member-uuid>","organizationId":"<org-uuid>","firstName":"Ada","lastName":"Lovelace"}' > update.json
pliant members update --input update.json --dry-run          # title is preserved when omitted
pliant members update --input update.json --yes --reason "Fix legal name"

echo '{"memberId":"<member-uuid>","organizationId":"<org-uuid>","roles":["CARDHOLDER","ACCOUNTANT"]}' > roles.json
pliant members roles set --input roles.json --dry-run            # lists roles added and removed
pliant members roles set --input roles.json --yes --reason "Add accountant" --confirm <member-uuid>

pliant members email set --input email.json --yes --reason "Mailbox moved" --confirm <member-uuid>
pliant members reactivate --input member.json --enable-live-invite --yes --reason "Returned" --confirm <member-uuid>
pliant members invitations resend --input member.json --enable-live-invite --yes --reason "Lost mail" --confirm <member-uuid>
pliant members mfa reset --input member.json --yes --reason "Lost phone" --confirm <member-uuid>
```

Every leaf except `update` needs `--confirm <memberId>`.
`invitations resend` and `reactivate` send a notification, so a live run needs `--enable-live-invite`.
Without it the leaf stays a dry run, or exits 2 when you pass approval flags.
`update`, `roles set`, `email set` and `reactivate` end with a paired readback (`verified=true`, `evidence=paired_readback`).
`invitations resend` and `mfa reset` report `outcome=accepted`, `verified=false`, `evidence=dispatch`.
`mfa reset` opens an MFA reset request that the member must confirm within 24 hours. Only then does the service reset the MFA enrolment. The phone number does not change.
The old name `request-phone-reset` still works as an alias.
The journal keeps no names, email or phone from the request. It stores `--reason` as written, so keep personal data out of it.

To find who can receive a card, list the members available for one card product variant.
The card configs read returns `cardProductId` and `cardProductVariantId` for each config.
The list is for discovery only. The issue request is checked again.

```sh
pliant members available-for-issuance --card-product <product-uuid> --card-product-variant <variant-uuid>
echo '{"cardProductId":"<product-uuid>","cardProductVariantId":"<variant-uuid>","q":"ada","teamIds":["<team-uuid>"]}' > issuance.json
pliant members available-for-issuance --input issuance.json --agent
```
