#!/bin/bash
# Exercise the Makefile without touching a keychain or invoking Xcode. A
# certificate-only fixture catches the case that broke contributor builds.
set -euo pipefail

cd "$(dirname "$0")/.."
fixture_dir=$(mktemp -d)
trap 'rm -rf "$fixture_dir"' EXIT

cat > "$fixture_dir/security" <<'EOF'
#!/bin/bash
case "$1" in
    find-identity) printf '%s\n' "$SIGNING_IDENTITIES" ;;
    find-certificate) printf '%s\n' 'certificate without a private key' ;;
esac
EOF
cat > "$fixture_dir/openssl" <<'EOF'
#!/bin/bash
cat > /dev/null
printf '%s\n' 'subject=' 'OU=ORPHAN1234' 'CN=Apple Development: Contributor'
EOF
chmod +x "$fixture_dir/security" "$fixture_dir/openssl"
export PATH="$fixture_dir:$PATH"

check_signing() {
    local label="$1" expected="$2" target output
    for target in build test run; do
        output=$(make -n "$target")
        if [[ "$output" != *"$expected"* ]]; then
            printf 'FAIL: %s (%s)\n%s\n' "$label" "$target" "$output"
            exit 1
        fi
    done
    printf 'PASS: %s\n' "$label"
}

export SIGNING_IDENTITIES='    0 valid identities found'
check_signing 'certificate without a valid identity uses ad-hoc' \
    'Debug CODE_SIGN_IDENTITY="-" DEVELOPMENT_TEAM="" CODE_SIGN_STYLE=Automatic'

SIGNING_IDENTITIES='  1) AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA "Apple Development: Contributor (TEAM123456)"
     1 valid identities found'
check_signing 'valid development identity supplies its team' \
    'Debug CODE_SIGN_IDENTITY="Apple Development" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="ORPHAN1234"'

SIGNING_IDENTITIES='  1) AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA "Apple Development: Contributor (TEAM123456)"
  2) BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB "Apple Development: Another Contributor (TEAM654321)"
     2 valid identities found'
check_signing 'multiple development identities select one team' \
    'Debug CODE_SIGN_IDENTITY="Apple Development" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="ORPHAN1234" PROVISIONING_PROFILE_SPECIFIER=""'

SIGNING_IDENTITIES='  1) AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA "Developer ID Application: Maintainer (6WFPL8B9FB)"
  2) BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB "Apple Development: Contributor (TEAM123456)"
     2 valid identities found'
check_signing 'Developer ID preserves project signing settings' 'Debug  '


# `install-adhoc` installs with the stable local identity, so the keychain
# grant survives the next build instead of asking again after every install.
install_output=$(make -n install-adhoc)
for expected in 'Scripts/sign-local.sh --identity-only' \
    '--sign "Codenotch Local Signing" /Applications/Codenotch.app'; do
    if [[ "$install_output" != *"$expected"* ]]; then
        printf 'FAIL: install-adhoc signs with the local identity\n%s\n' "$install_output"
        exit 1
    fi
done
printf 'PASS: install-adhoc signs with the local identity\n'

# `--identity-only` creates (or finds) the identity and stops: it must not quit
# the running app nor re-sign anything.
cat > "$fixture_dir/codesign" <<'EOF2'
#!/bin/bash
echo "codesign must not run" >&2; exit 9
EOF2
cat > "$fixture_dir/osascript" <<'EOF2'
#!/bin/bash
echo "osascript must not run" >&2; exit 9
EOF2
chmod +x "$fixture_dir/codesign" "$fixture_dir/osascript"
SIGNING_IDENTITIES='  1) AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA "Codenotch Local Signing"
     1 identities found'
if ! Scripts/sign-local.sh --identity-only > /dev/null; then
    printf 'FAIL: sign-local.sh --identity-only stops after the identity\n'
    exit 1
fi
printf 'PASS: sign-local.sh --identity-only stops after the identity\n'



# Without the local identity (it could not be created), `install-adhoc` keeps
# the ad-hoc signature the build already has and still opens the app, instead
# of stopping halfway with the new bundle copied but never launched.
cat > "$fixture_dir/openssl" <<'EOF2'
#!/bin/bash
echo "openssl unavailable" >&2; exit 1
EOF2
chmod +x "$fixture_dir/openssl"
export SIGNING_IDENTITIES='     0 identities found'
sign_block=$(make -n install-adhoc | awk 'on&&/codesign --verify/{exit} /sign-local.sh --identity-only/{on=1} on{print}')
if ! fallback_output=$(bash -c "$sign_block" 2>&1); then
    printf 'FAIL: install-adhoc falls back to ad-hoc without the identity\n%s\n%s\n' "$sign_block" "$fallback_output"
    exit 1
fi
if [[ "$fallback_output" != *"keeping the ad-hoc signature"* ]]; then
    printf 'FAIL: install-adhoc says it kept the ad-hoc signature\n%s\n' "$fallback_output"
    exit 1
fi
printf 'PASS: install-adhoc falls back to ad-hoc without the identity\n'

