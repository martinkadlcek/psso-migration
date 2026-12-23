#!/bin/bash
# Unit tests for psso-disconnect.sh and psso-ws1-reinstall-profile.sh.
# dsconfigad, dscl, killall and hubcli are fakes; nothing touches this Mac.
set -u

RES="$(cd "$(dirname "$0")/../pSSO Migration/Resources" && pwd)"
FAKE="$(mktemp -d -t pssofake)"
trap 'rm -rf "$FAKE"' EXIT
export FAKE
mkdir -p "$FAKE/bin"
PASS=0; FAIL=0
assert() {
    local name="$1"; shift
    if "$@"; then PASS=$((PASS+1)); echo "  ok   $name"; else FAIL=$((FAIL+1)); echo "  FAIL $name"; fi
}
called() { grep -q -- "$1" "$FAKE/calls"; }
not_called() { ! called "$1"; }

cat >"$FAKE/bin/dsconfigad" <<'FAKEBIN'
#!/bin/bash
[ "$1" = "-show" ] && { [ -f "$FAKE/bound" ] && echo "Active Directory Forest = corp.example.com"; exit 0; }
echo "dsconfigad $*" >>"$FAKE/calls"
case "$*" in
    -leave)            [ -f "$FAKE/leave_works" ] && rm -f "$FAKE/bound" ;;
    "-force -remove"*) [ -f "$FAKE/force_works" ] && rm -f "$FAKE/bound" ;;
esac
exit 0
FAKEBIN
# shellcheck disable=SC2016
printf '#!/bin/bash\necho "killall $*" >>"$FAKE/calls"\n' >"$FAKE/bin/killall"
printf '#!/bin/bash\nexit 0\n' >"$FAKE/bin/dscl"
cat >"$FAKE/hubcli" <<'FAKEBIN'
#!/bin/bash
echo "hubcli $*" >>"$FAKE/calls"
[ "$2" = "--list" ] && cat "$FAKE/profiles.json"
exit 0
FAKEBIN
chmod +x "$FAKE/bin"/* "$FAKE/hubcli"
PATH="$FAKE/bin:$PATH"

# shellcheck source=/dev/null
source "$RES/psso-disconnect.sh"
# Used by the sourced scripts.
# shellcheck disable=SC2034
{ LOG="$FAKE/log"; BACKUP_DIR="$FAKE/backups"; SETTLE_SECONDS=0; }

scenario() { rm -f "$FAKE"/{bound,leave_works,force_works}; : >"$FAKE/calls"; local f; for f in "$@"; do touch "$FAKE/$f"; done; }

echo "== not bound =="
scenario
disconnect >/dev/null 2>&1; rc=$?
assert "succeeds" test $rc -eq 0
assert "dsconfigad left alone" not_called "dsconfigad"

echo "== -leave works =="
scenario bound leave_works
out="$(disconnect 2>/dev/null)"; rc=$?
assert "succeeds" test $rc -eq 0
assert "no forced removal" not_called "-force"
assert "accounts cleaned afterwards" bash -c '[[ "$1" == *"Cleanup finished"* ]]' _ "$out"

echo "== -leave fails, forced removal works =="
scenario bound force_works
disconnect >/dev/null 2>&1; rc=$?
assert "succeeds" test $rc -eq 0
assert "leave tried first" called "dsconfigad -leave"
assert "only placeholder credentials" called "-force -remove -username none -password none"

echo "== nothing works =="
scenario bound
out="$(disconnect 2>/dev/null)"; rc=$?
assert "fails" test $rc -ne 0
assert "accounts not touched" test -z "$out"

echo "== Workspace ONE profile reinstall =="
# shellcheck source=/dev/null
source "$RES/psso-ws1-reinstall-profile.sh"
# shellcheck disable=SC2034
HUBCLI="$FAKE/hubcli"
scenario
echo '{"Profiles":[{"Name":"Wi-Fi","Id":11},{"Name":"macOS - PlatformSSO","Id":42}]}' >"$FAKE/profiles.json"
reinstall_profile; rc=$?
assert "succeeds" test $rc -eq 0
assert "installs the matching profile" called "profiles --install 42"
scenario
echo '{"Profiles":[{"Name":"Wi-Fi","Id":11}]}' >"$FAKE/profiles.json"
reinstall_profile 2>/dev/null; rc=$?
assert "fails without a match" test $rc -ne 0
assert "installs nothing" not_called "--install"

echo
echo "passed=$PASS failed=$FAIL"
[ "$FAIL" -eq 0 ]
