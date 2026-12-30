# Verify a release

Each release carries these files:

- `pliant-darwin-arm64.tar.gz` and `pliant-darwin-amd64.tar.gz`: the archives.
- `pliant-darwin-arm64.tar.gz.sha256` and `pliant-darwin-amd64.tar.gz.sha256`: one checksum line for each archive.
- `SHA256SUMS`: the checksum lines of both archives.
- `SHA256SUMS.sig`: the signature of `SHA256SUMS` (ECDSA P-256 with SHA-256, DER).
- `pliant-cli-signing-key.pem`: the public signing key.

The installer checks the signature and the SHA-256 digest of the archive.
Use the steps below when you want to check the release by hand.

## 1. Download the files

Replace `vX.Y.Z` with the release tag.

```sh
mkdir pliant-release && cd pliant-release
gh release download vX.Y.Z --repo pliant-public/pliant-cli
```

Without `gh`, download the same files from the release page in a browser.

## 2. Check the checksum of your archive

```sh
grep ' pliant-darwin-arm64.tar.gz$' SHA256SUMS | shasum -a 256 -c -
```

Use `pliant-darwin-amd64.tar.gz` on an Intel Mac.
The command prints `pliant-darwin-arm64.tar.gz: OK`.

## 3. Check the signature of SHA256SUMS

Fetch the key from the `main` branch under a separate name. Never rely on the key bundled with the release alone.

```sh
curl -fsSL https://raw.githubusercontent.com/pliant-public/pliant-cli/main/pliant-cli-signing-key.pem -o trusted.pem
openssl pkey -pubin -in trusted.pem -outform DER | shasum -a 256
```

The current key has this fingerprint:

```text
fd585284cb3ca6f007c87fe9f5b149972d81a42d44429bdec0ae4da643880a76
```

The pull request that published the key states the same fingerprint.
If the fingerprints differ, do not install the archive.

Verify the signature with that key.

```sh
openssl dgst -sha256 -verify trusted.pem -signature SHA256SUMS.sig SHA256SUMS
```

Install only if the command prints `Verified OK`.

## 4. Optional: build provenance

If the release publishes build attestations, you can check them with the GitHub CLI.
This step is optional. A release without attestations is still valid when steps 2 and 3 pass.

```sh
gh attestation verify pliant-darwin-arm64.tar.gz --repo pliant-public/pliant-cli
```
