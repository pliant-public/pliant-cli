# Transfer write safety

Paired checks for transfer invoice upload and withdrawal. The general contract is in [write safety](write-safety.md).

`transfers invoice upload` sends one multipart `POST /api/external-transfer-attachments` with the part `attachment`.
The CLI opens the file once and checks the PDF header and the 5120000 byte limit on the open handle. A refusal is exit 2 before any request.
The route has no read route for an attachment, so the evidence is the response. The command reports `verified=false` and `evidence=response`.
A 2xx response without an attachment ID returns exit 5. The journal keeps the attachment ID of an applied upload and never the file contents or a signed URL.
The command does not link the invoice. Pass the attachment ID as `invoiceAttachmentId` to `transfers update`. That step has its own dry run, approval and paired readback.
The same content uploaded again before it is linked returns the same attachment ID (server behavior).

`transfers withdraw` reads the transfer first. A transfer that is not NEEDS_APPROVAL or FAILED returns exit 6 `TRANSFER_NOT_WITHDRAWABLE` and sends nothing.
It sends `PATCH /api/external-transfers/{id}/status` with `{"status":"DRAFT"}`. The readback requires the status DRAFT. A mismatch returns exit 5.
Only the creator can withdraw. The server enforces this and a refusal returns exit 3.
