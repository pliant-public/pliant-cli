# Write safety: accounting setup and split replacement

Custom-field setup writes use organization-scoped preflight and bounded independent readback.
Creates send only the supplied fields. Readback compares the fields in the request body.
An ID alone does not prove the update succeeded.
Updates of custom fields and options are destructive and require `--confirm <id>`. The dry-run shows this requirement.
Updates preserve omitted optional settings. Integration-owned definitions and options are rejected.
Deletion requires an inactive target. Backend linkage restrictions still apply.

`accounting dimensions delete` reads the target before the dry-run and before the approval prompt.
The preview shows the name and status. A missing target fails before dispatch.
An ACTIVE target fails before dispatch with exit 2 and `DIMENSION_ACTIVE`. Deactivate it first with `accounting dimensions update`.
The agent output adds an `impact` object: `status`, `linkedAccountEntries`, `linkageCheck`, and `cardLinksChecked`.

For a project, the CLI reads `totalCount` from the account-entry export, filtered by the project ID.
The preview shows `linked account entries: N`. The CLI reads no rows and keeps none.
The count does not include card links. `cardLinksChecked` stays `false`.
If the count read fails, the preview shows the count as unknown with a warning. The delete stays possible.

For suppliers, subcategories, and VAT rates, no count is available. The server checks the links at delete time.
The server rejects an in-use dimension with HTTP 400 and an `errorCode`.
The CLI maps a known code to a definite rejection: exit 6, `DIMENSION_IN_USE` or `DIMENSION_ACTIVE`, and a journal entry `rejected`.
Any other 400 keeps the generic `BAD_REQUEST` failure.

`accounting split set` replaces the complete split collection with one request.
Supply every coding field, exact decimal FX amounts, and the existing index-zero ID.
Omitting a row deletes it. The preview identifies retained, added, and removed rows.
Approval requires the transaction ID through `--confirm`, plus normal write approval and an agent reason.
The CLI verifies row IDs, coding, FX amounts, and settlement totals in the response and independent readback.
Unknown or conflicting results return exit 5. No mutation is replayed automatically.
Accounting journal entries keep changed field names and the IDs that were sent.
They omit free-text values such as names, descriptions and custom-field text.

`accounting project-teams assign` and `accounting project-teams unassign` change one project-team pair per request.
Both commands read the project from the organization project list before the dry-run and before the approval prompt.
The project must belong to the selected organization.
A missing project fails before dispatch with exit 2. An unreadable list or a reached page bound fails with exit 8 and no request.
Assigning a team that is already assigned fails with exit 2 and `TEAM_ALREADY_ASSIGNED`. Unassigning a missing pair fails with `TEAM_NOT_ASSIGNED`.
The preview shows the project name, status and team count, and `teams: N -> M`. Agent dry-run data adds `teams` and `privacy` with `before` and `after`.
The first team makes the project private. Removing the last team makes the project public. Both cases show a warning.
Unassign is destructive and requires `--confirm <projectId>`.
Readback reads the same project and checks that `teamIds` contains (assign) or lacks (unassign) the team. Any other result returns exit 5. The CLI never replays the request.
`accounting dimensions update` for a PROJECT warns when `teamIds` is empty and the project has teams. The empty list removes every team.
