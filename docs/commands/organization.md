# Organization

## Organization memberships

A member can belong to several organizations. `organization memberships` shows each membership and marks the active one.
The active one is the `organizationId` claim of the access token. The command uses the REST API only. `--source mcp` fails before authentication.
`organization switch` makes another organization active (see below).

```sh
pliant organization memberships            # table: name, status, active, ID
pliant organization memberships --agent    # data.memberships[], data.activeOrganizationId
```

The list shows every membership, including `INVITED` and `DEACTIVATED` ones.

## Organization switch

`organization switch --org <uuid>` makes another organization active. It sends `POST /api/members/switch-to-org/{organizationId}` (MCP tool `switch_organization`).
The command uses the REST API only. `--source mcp` fails before authentication.

```sh
pliant organization switch --org <org-uuid> --dry-run
pliant organization switch --org <org-uuid> --yes --reason "Month-end close for the second entity"
pliant whoami --agent                                   # data.activeOrganization is the new organization
```

The switch is server side and shared. It changes the active organization of the web app, the mobile app and other sessions.
The dry run and the approval prompt show this warning.

Before it sends anything, the CLI checks two things:

- The target is in your memberships. Otherwise exit 3 `ORGANIZATION_NOT_ACCESSIBLE`.
- The membership is not `DEACTIVATED`. Otherwise exit 3 `MEMBERSHIP_DEACTIVATED`.

The target already active gives exit 6 `NO_CHANGE`. A dry run runs the same checks.

The CLI does not read `CLI_ACCESS` of the target organization. The server does.
A target without `CLI_ACCESS` gives HTTP 403 with `errorCode` `CLI_ACCESS_DISABLED`. The CLI maps it to exit 3 `CLI_ACCESS_DISABLED`.
The switch did not happen, the CLI does not refresh the session, and the journal records `failed`.
Any other 403 stays exit 3 `ACCESS_DENIED`.

You can switch only to an organization where your membership is active and CLI access is on.

After the switch, the CLI refreshes the API session and reads the `organizationId` claim of the new token.
A match reports `verified=true`. The refresh uses the session lock and the private session file. It never starts a login.
A mismatch, an unreadable claim or a failed refresh exits 5. The message says that the switch may have happened on the server.
When the refresh needs a new login, exit 5 carries the code `REAUTH_REQUIRED`. Run `pliant auth login` in your terminal.
The CLI never replays the switch. Run `pliant whoami` and `pliant organization memberships` before you try again.
The journal records the from and to organization IDs, and never the organization names.
