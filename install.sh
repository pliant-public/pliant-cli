#!/bin/bash
# Install the standalone CLI from a GitHub release. No language runtime required.
# GITHUB_TOKEN is optional. Without it, the installer sends unauthenticated requests (public repository).
# With it, the installer sends the token as a bearer header (private repository).
# Uses the existing installer's verified-download and atomic-publication flow.
if [ -z "${BASH_VERSION:-}" ]; then
  echo "install.sh: this installer requires Bash; invoke it with 'bash', not 'sh'." >&2
  exit 2
fi

set -euo pipefail

DRY_RUN=0
UNINSTALL=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --uninstall) UNINSTALL=1 ;;
    *)
      echo "install.sh: unknown argument: $arg" >&2
      exit 1
      ;;
  esac
done

API_BASE="${PLIANT_GITHUB_API:-https://api.github.com}"
# The public publication rewrites the next line. Keep it as one line.
DEFAULT_REPO="pliant-public/pliant-cli"
REPO="${PLIANT_REPO:-$DEFAULT_REPO}"
# Built-in public signing key (PEM, ECDSA P-256) for the public repository: the public half of the KMS key
# that signs SHA256SUMS. Never read it from a release. If it is empty, an install from the public repository fails.
# SHA-256 of the DER key: fd585284cb3ca6f007c87fe9f5b149972d81a42d44429bdec0ae4da643880a76
SIGNING_KEY_PEM='-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEmR4D09FEnwSVr2RvH1VrmLmhmRxt
dKKxFP9iGvjnUIi5B4Pf8SyQQxtS+BfS6YmpM+W5ZgPwpVbcvDoE1cqKlw==
-----END PUBLIC KEY-----'
# Only this repository publishes SHA256SUMS.sig. Other repositories keep the .sha256 check alone.
SIGNED_REPO="pliant-public/pliant-cli"
INSTALL_DIR="${PLIANT_INSTALL_DIR:-$HOME/.local/bin}"
PLIANT_HOME="${PLIANT_HOME:-$HOME/.local/lib/pliant}"
# Session and journal data. The installer never touches it.
DATA_DIR="$HOME/Library/Application Support/pliant-cli"
# The only folder names under PLIANT_HOME that the installer owns: release tags it extracted.
VERSION_DIR_PATTERN='^v[0-9]+\.[0-9]+\.[0-9]+(-(dev|beta)\.[a-zA-Z0-9]+)?$'

if [[ "$INSTALL_DIR" == *$'\n'* || "$INSTALL_DIR" == *$'\r'* || "$PLIANT_HOME" == *$'\n'* || "$PLIANT_HOME" == *$'\r'* ]]; then
  echo "install.sh: PLIANT_INSTALL_DIR and PLIANT_HOME must not contain newline characters." >&2
  exit 1
fi

# Print the version folder that the wrapper or symlink at $1 points to, when it points into PLIANT_HOME.
# Print nothing for any other file, so callers never act on something this installer did not create.
owned_wrapper_target() {
  local path="$1" line target=""
  if [ -L "$path" ]; then
    target=$(readlink "$path")
  elif [ -f "$path" ]; then
    line=$(sed -n '2p' "$path")
    case "$line" in
      "exec '"*"/pliant' \"\$@\"")
        target=${line#"exec '"}
        target=${target%"' \"\$@\""}
        ;;
    esac
  fi
  case "$target" in
    "$PLIANT_HOME"/*/pliant) printf '%s\n' "${target%/pliant}" ;;
  esac
}

if [ "$UNINSTALL" = "1" ]; then
  removed=0
  install_path="${INSTALL_DIR}/pliant"
  if [ -e "$install_path" ] || [ -L "$install_path" ]; then
    if [ -n "$(owned_wrapper_target "$install_path")" ]; then
      rm -f "$install_path"
      echo "install.sh: removed ${install_path}"
      removed=1
    else
      echo "install.sh: kept ${install_path}: this installer did not create it."
    fi
  fi
  if [ -d "$PLIANT_HOME" ] && [ ! -L "$PLIANT_HOME" ]; then
    for entry in "$PLIANT_HOME"/* "$PLIANT_HOME"/.tmp-* "$PLIANT_HOME"/.install-*.lock; do
      [ -e "$entry" ] || continue
      [ -L "$entry" ] && continue
      name=${entry##*/}
      if [ -d "$entry" ] && { [[ "$name" =~ $VERSION_DIR_PATTERN ]] || [[ "$name" == .tmp-v* ]] || [[ "$name" == .install-v*.lock ]]; }; then
        rm -rf "$entry"
        echo "install.sh: removed ${entry}"
        removed=1
      fi
    done
    if rmdir "$PLIANT_HOME" 2>/dev/null; then
      echo "install.sh: removed ${PLIANT_HOME}"
      removed=1
    else
      echo "install.sh: kept ${PLIANT_HOME}: it holds files this installer did not create."
    fi
  fi
  if [ "$removed" = "0" ]; then
    echo "install.sh: nothing to remove."
  fi
  echo "install.sh: kept your session and journal data in ${DATA_DIR}"
  echo "To delete it, run: rm -r \"${DATA_DIR}\""
  exit 0
fi

os_name=$(uname -s)
case "$os_name" in
  Darwin) platform=darwin ;;
  *)
    echo "install.sh: unsupported OS: $os_name (supported: macOS arm64 and x64)." >&2
    echo "Next step: build from source with 'go build ./cmd/pliant' (see README.md, Install), or contact support." >&2
    exit 1
    ;;
esac

arch_name=$(uname -m)
case "$arch_name" in
  arm64) arch=arm64 ;;
  x86_64) arch=amd64 ;;
  *)
    echo "install.sh: unsupported architecture: $arch_name (supported: macOS arm64 and x64)." >&2
    echo "Next step: build from source with 'go build ./cmd/pliant' (see README.md, Install), or contact support." >&2
    exit 1
    ;;
esac

asset_name="pliant-${platform}-${arch}.tar.gz"
sha_asset_name="${asset_name}.sha256"

if [ -n "${PLIANT_VERSION:-}" ] && [[ ! "$PLIANT_VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-(dev|beta)\.[a-zA-Z0-9]+)?$ ]]; then
  echo 'install.sh: PLIANT_VERSION must be a stable, DEV, or beta release tag.' >&2; exit 1
fi
if [[ ! "$REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then exit 1; fi
case "$API_BASE" in
  https://api.github.com) ;;
  http://127.0.0.1:*) [ "${PLIANT_INSTALL_TEST_MODE:-}" = 1 ] || exit 1 ;;
  *) echo 'install.sh: unsupported GitHub API origin.' >&2; exit 1 ;;
esac
require_signature=0
if [ "$REPO" = "$SIGNED_REPO" ]; then
  require_signature=1
  if [ -z "${SIGNING_KEY_PEM//[[:space:]]/}" ]; then
    echo "install.sh: this installer has no built-in signing key; not installing from ${REPO}." >&2
    exit 1
  fi
  if ! command -v openssl >/dev/null 2>&1; then
    echo "install.sh: cannot verify the release signature: openssl is not installed; not installing." >&2
    exit 1
  fi
fi
if [ -n "${PLIANT_VERSION:-}" ]; then
  release_url="${API_BASE}/repos/${REPO}/releases/tags/${PLIANT_VERSION}"
else
  release_url="${API_BASE}/repos/${REPO}/releases/latest"
fi

work_dir=$(mktemp -d "${TMPDIR:-/tmp}/pliant-install.XXXXXX")
install_lock=""
install_lock_owned=0
extract_tmp=""
cleanup() {
  rm -rf "$work_dir"
  if [ -n "$extract_tmp" ]; then rm -rf "$extract_tmp"; fi
  if [ "$install_lock_owned" = "1" ] && [ -n "$install_lock" ]; then rmdir "$install_lock" 2>/dev/null || true; fi
}
trap cleanup EXIT INT TERM

release_body="$work_dir/release.json"

# Feed the authorization header through curl's stdin config. This keeps the
# token out of curl's process arguments, temporary files, and output.
# Without a token, curl sends no Authorization header.
curl_with_token() {
  if [ -n "${GITHUB_TOKEN:-}" ]; then
    printf 'header = "Authorization: Bearer %s"\n' "$GITHUB_TOKEN" | curl --config - "$@"
  else
    curl "$@"
  fi
}

http_status=$(curl_with_token -sS \
  -H "Accept: application/vnd.github+json" \
  -o "$release_body" \
  -w '%{http_code}' \
  "$release_url") || {
  echo "install.sh: could not reach ${API_BASE} - check your network connection." >&2
  exit 1
}
case "$http_status" in
  200) ;;
  401|403)
    echo "install.sh: GitHub API returned ${http_status} for ${release_url}." >&2
    if [ -n "${GITHUB_TOKEN:-}" ]; then
      echo "Your GITHUB_TOKEN is missing the 'Contents: read' scope on ${REPO}, has expired, or (for an org repo with SSO) has not been SSO-authorized for this organization." >&2
    else
      echo "GitHub refused the unauthenticated request (rate limit, or the repository is private). Set GITHUB_TOKEN to retry with a token." >&2
    fi
    exit 1
    ;;
  404)
    echo "install.sh: GitHub API returned 404 for ${release_url}." >&2
    if [ -n "${PLIANT_VERSION:-}" ]; then
      echo "No release tagged '${PLIANT_VERSION}' exists in ${REPO}." >&2
    else
      echo "No latest stable release is available in ${REPO}. Set PLIANT_VERSION to an explicit candidate tag if needed." >&2
    fi
    exit 1
    ;;
  *)
    echo "install.sh: GitHub API returned unexpected HTTP ${http_status} for ${release_url}." >&2
    exit 1
    ;;
esac

# Extract the release's "tag_name" (e.g. "v0.1.0") from GitHub's pretty-printed
# JSON. This names the versioned directory under PLIANT_HOME the tarball is
# extracted into. No jq dependency (see below).
tag_name=$(awk -F'"' '/^  "tag_name":/ { print $4; exit }' "$release_body")
if [[ ! "$tag_name" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-(dev|beta)\.[a-zA-Z0-9]+)?$ ]]; then
  echo 'install.sh: release metadata contains no supported tag.' >&2
  exit 1
fi
if ! awk '/^  "draft": false,?$/ { found = 1 } END { exit !found }' "$release_body"; then
  echo 'install.sh: release metadata must identify a published release.' >&2
  exit 1
fi
if [ -n "${PLIANT_VERSION:-}" ]; then
  if [ "$tag_name" != "$PLIANT_VERSION" ]; then
    echo 'install.sh: release tag differs from PLIANT_VERSION.' >&2
    exit 1
  fi
else
  if [[ ! "$tag_name" =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] ||
    ! awk '/^  "prerelease": false,?$/ { found = 1 } END { exit !found }' "$release_body"; then
    echo 'install.sh: Latest must identify a stable semantic version, not a prerelease.' >&2
    exit 1
  fi
fi

# Extract "id" for the asset whose "name" matches, from GitHub's pretty-printed
# release JSON (each asset object lists "url", then "id", ... then "name" in
# that order). No jq dependency: this needs to run on a machine with nothing
# but curl/Bash/shasum/tar installed, without a language runtime.
find_asset_url() {
  target_name="$1"
  awk -v target="\"name\": \"${target_name}\"" '
    /"url": "/ { url_line = $0 }
    index($0, target) > 0 { print url_line; found = 1; exit }
    END { if (!found) exit 1 }
  ' "$release_body" | sed -E 's/^[^"]*"url": "([^"]*)".*/\1/'
}

tarball_asset_url=$(find_asset_url "$asset_name") || {
  echo "install.sh: no '${asset_name}' asset found on the release at ${release_url}." >&2
  exit 1
}
sha_asset_url=$(find_asset_url "$sha_asset_name") || {
  echo "install.sh: no '${sha_asset_name}' asset found on the release at ${release_url}." >&2
  exit 1
}

sums_asset_url=""
sig_asset_url=""
if [ "$require_signature" = "1" ]; then
  sums_asset_url=$(find_asset_url "SHA256SUMS") || {
    echo "install.sh: no 'SHA256SUMS' asset found on the release at ${release_url}; not installing." >&2
    exit 1
  }
  sig_asset_url=$(find_asset_url "SHA256SUMS.sig") || {
    echo "install.sh: no 'SHA256SUMS.sig' asset found on the release at ${release_url}; not installing." >&2
    exit 1
  }
fi

for url in "$tarball_asset_url" "$sha_asset_url" ${sums_asset_url:+"$sums_asset_url"} ${sig_asset_url:+"$sig_asset_url"}; do
  case "$url" in "$API_BASE/repos/$REPO/releases/assets/"*) ;;
    *) echo 'install.sh: untrusted asset URL.' >&2; exit 1 ;;
  esac
done
target_dir="${PLIANT_HOME}/${tag_name}"
install_path="${INSTALL_DIR}/pliant"

if [ "$DRY_RUN" = "1" ]; then
  echo "install.sh: dry run - would download:"
  echo "  tarball: $tarball_asset_url"
  echo "  sha256:  $sha_asset_url"
  if [ "$require_signature" = "1" ]; then
    echo "  sums:    $sums_asset_url"
    echo "  sig:     $sig_asset_url"
  fi
  echo "  extract to: ${target_dir}/"
  echo "  wrapper:    ${install_path}"
  exit 0
fi

tarball_path="$work_dir/$asset_name"
sha_path="$work_dir/$sha_asset_name"

download_asset() {
  url="$1"
  out="$2"
  status=$(curl_with_token -sS \
    -H "Accept: application/octet-stream" \
    -o "$out" \
    -w '%{http_code}' \
    -L \
    "$url") || {
    echo "install.sh: download failed for ${url}" >&2
    exit 1
  }
  if [ "$status" != "200" ]; then
    echo "install.sh: download of ${url} returned HTTP ${status}." >&2
    exit 1
  fi
}

download_asset "$tarball_asset_url" "$tarball_path"
download_asset "$sha_asset_url" "$sha_path"
sums_path="$work_dir/SHA256SUMS"
sig_path="$work_dir/SHA256SUMS.sig"
if [ "$require_signature" = "1" ]; then
  download_asset "$sums_asset_url" "$sums_path"
  download_asset "$sig_asset_url" "$sig_path"
fi
unset GITHUB_TOKEN

checksum_lines=$(wc -l <"$sha_path" | tr -d '[:space:]')
expected_hash=$(awk 'NR == 1 { print $1 }' "$sha_path")
expected_name=$(awk 'NR == 1 { print $2 }' "$sha_path")
expected_name=${expected_name#\*}
if [ "$checksum_lines" != "1" ] || [[ ! "$expected_hash" =~ ^[0-9A-Fa-f]{64}$ ]] || [ "$expected_name" != "$asset_name" ]; then
  echo "install.sh: malformed checksum asset for ${asset_name}; expected one '<sha256>  ${asset_name}' record." >&2
  exit 1
fi

if command -v sha256sum >/dev/null 2>&1; then
  actual_hash=$(sha256sum "$tarball_path" | awk '{ print $1 }')
elif command -v shasum >/dev/null 2>&1; then
  actual_hash=$(shasum -a 256 "$tarball_path" | awk '{ print $1 }')
else
  echo "install.sh: cannot verify the release: neither sha256sum nor shasum is installed." >&2
  exit 1
fi

actual_hash_lower=$(printf '%s' "$actual_hash" | tr 'A-F' 'a-f')
expected_hash_lower=$(printf '%s' "$expected_hash" | tr 'A-F' 'a-f')
if [ "$actual_hash_lower" != "$expected_hash_lower" ]; then
  echo "install.sh: checksum verification failed for ${asset_name}. The download may be corrupt or tampered with; not installing." >&2
  exit 1
fi

if [ "$require_signature" = "1" ]; then
  # Trust only the key built into this script. The key file on the release is never read.
  key_path="$work_dir/signing-key.pem"
  printf '%s\n' "$SIGNING_KEY_PEM" >"$key_path"
  if ! openssl dgst -sha256 -verify "$key_path" -signature "$sig_path" "$sums_path" >/dev/null 2>&1; then
    echo "install.sh: the signature of SHA256SUMS does not verify with the built-in key; not installing." >&2
    exit 1
  fi
  signed_hash=$(awk -v name="$asset_name" '
    { n = $2; sub(/^\*/, "", n) }
    n == name { count++; hash = $1 }
    END { if (count == 1) print hash }
  ' "$sums_path")
  if [[ ! "$signed_hash" =~ ^[0-9A-Fa-f]{64}$ ]]; then
    echo "install.sh: ${asset_name} is not listed exactly once in the signed SHA256SUMS; not installing." >&2
    exit 1
  fi
  signed_hash_lower=$(printf '%s' "$signed_hash" | tr 'A-F' 'a-f')
  if [ "$actual_hash_lower" != "$signed_hash_lower" ]; then
    echo "install.sh: ${asset_name} does not match the signed SHA256SUMS; not installing." >&2
    exit 1
  fi
  echo "install.sh: verified the signature of SHA256SUMS and the checksum of ${asset_name}."
fi

archive_root=${asset_name%.tar.gz}
archive_listing="$work_dir/archive.list"
if ! tar -tzf "$tarball_path" >"$archive_listing"; then
  echo "install.sh: ${asset_name} is not a readable tar.gz archive." >&2
  exit 1
fi
while IFS= read -r entry; do
  case "$entry" in
    "$archive_root"|"$archive_root/"|"$archive_root/"*) ;;
    *)
      echo "install.sh: unsafe archive entry outside ${archive_root}/: ${entry}" >&2
      exit 1
      ;;
  esac
  case "/$entry/" in
    */../*)
      echo "install.sh: unsafe parent traversal in archive entry: ${entry}" >&2
      exit 1
      ;;
  esac
done <"$archive_listing"
if tar -tvzf "$tarball_path" | awk 'substr($1, 1, 1) == "l" || substr($1, 1, 1) == "h" { found = 1 } END { exit found ? 0 : 1 }'; then
  echo "install.sh: archive contains a symbolic or hard link; refusing to extract it." >&2
  exit 1
fi

# Extract into a fresh sibling directory *under PLIANT_HOME* (same filesystem
# as $target_dir, so the final mv below is a single rename, not a cross-device
# copy) first, then swap it into place - so a partially-extracted tarball
# never becomes the live $target_dir (which the wrapper below points at).
mkdir -p "$PLIANT_HOME"
install_lock="${PLIANT_HOME}/.install-${tag_name}.lock"
if ! mkdir "$install_lock" 2>/dev/null; then
  echo "install.sh: another install of ${tag_name} is already in progress (${install_lock})." >&2
  exit 1
fi
install_lock_owned=1
extract_tmp="${PLIANT_HOME}/.tmp-${tag_name}-$$"
rm -rf "$extract_tmp"
mkdir -p "$extract_tmp"
tar -xzf "$tarball_path" -C "$extract_tmp" --strip-components=1
if [ ! -f "$extract_tmp/pliant" ] || [ -L "$extract_tmp/pliant" ]; then
  echo "install.sh: archive is missing the expected pliant binary." >&2
  exit 1
fi
chmod 755 "$extract_tmp/pliant"
# Newer releases ship their licence and third-party notices next to the binary.
# Older releases have neither file, so a missing file is accepted. A link or a non-file is refused.
licence_files_present=1
for licence_file in LICENCE THIRD_PARTY_NOTICES; do
  if [ -L "$extract_tmp/$licence_file" ] || { [ -e "$extract_tmp/$licence_file" ] && [ ! -f "$extract_tmp/$licence_file" ]; }; then
    echo "install.sh: archive entry ${licence_file} is not a regular file; not installing." >&2
    exit 1
  fi
  if [ -f "$extract_tmp/$licence_file" ]; then
    chmod 644 "$extract_tmp/$licence_file"
  else
    licence_files_present=0
  fi
done
if [ -L "$target_dir" ]; then
  echo "install.sh: existing target ${target_dir} is a symbolic link; refusing to install through it." >&2
  exit 1
elif [ -e "$target_dir" ]; then
  # Release tags are immutable. Reuse an existing byte-identical installation without creating a
  # gap in the live directory; refuse a partial or modified target rather than deleting it.
  if ! diff -qr "$extract_tmp" "$target_dir" >/dev/null 2>&1; then
    echo "install.sh: existing ${target_dir} differs from the verified ${tag_name} release; refusing to replace it automatically." >&2
    exit 1
  fi
  rm -rf "$extract_tmp"
else
  mv "$extract_tmp" "$target_dir"
fi

# Install (or replace) the wrapper atomically: write to a temp file in the
# same directory, then rename over the final path in one filesystem op, so a
# `pliant` invocation concurrent with a re-install never observes a
# half-written wrapper.
mkdir -p "$INSTALL_DIR"
previous_dir=$(owned_wrapper_target "$install_path")
wrapper_tmp="${INSTALL_DIR}/.pliant.tmp.$$"
quote_for_sh() {
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}
quoted_binary=$(quote_for_sh "$target_dir/pliant")
cat >"$wrapper_tmp" <<WRAPPER
#!/bin/sh
exec $quoted_binary "\$@"
WRAPPER
chmod 755 "$wrapper_tmp"
mv -f "$wrapper_tmp" "$install_path"

# Keep the active version and one previous version. Remove older version folders this installer owns.
# Only real directories that match the release tag pattern are candidates. Nothing else is touched.
keep_previous=""
if [ -n "$previous_dir" ] && [ "$previous_dir" != "$target_dir" ] && [ -d "$previous_dir" ] && [ ! -L "$previous_dir" ]; then
  keep_previous="$previous_dir"
fi
candidates=()
for entry in "$PLIANT_HOME"/v*; do
  name=${entry##*/}
  if [ -d "$entry" ] && [ ! -L "$entry" ] && [[ "$name" =~ $VERSION_DIR_PATTERN ]] && [ "$entry" != "$target_dir" ]; then
    candidates+=("$entry")
  fi
done
if [ -z "$keep_previous" ] && [ "${#candidates[@]}" -gt 0 ]; then
  # No previous wrapper target (a reinstall of the same version): keep the most recently modified folder.
  keep_previous=$(ls -dt "${candidates[@]}" | head -n 1)
fi
for entry in ${candidates[@]+"${candidates[@]}"}; do
  [ "$entry" = "$keep_previous" ] && continue
  rm -rf "$entry"
  echo "install.sh: removed old version ${entry}"
done

case ":$PATH:" in
  *":${INSTALL_DIR}:"*) ;;
  *)
    echo "install.sh: ${INSTALL_DIR} is not on your PATH."
    echo "Add this to your shell profile (~/.zshrc, ~/.bashrc, ...):"
    echo "  export PATH=\"${INSTALL_DIR}:\$PATH\""
    ;;
esac

echo "install.sh: installed ${install_path} -> ${target_dir}/pliant"
if [ "$licence_files_present" = 1 ]; then
  echo "Pliant CLI is proprietary software. Licence: ${target_dir}/LICENCE. Third-party notices: ${target_dir}/THIRD_PARTY_NOTICES."
fi
env -u GITHUB_TOKEN "$install_path" --version
