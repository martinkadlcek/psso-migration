#!/bin/bash
# Unit tests for psso-demobilize.sh using a fake dscl/dsconfigad/dseditgroup.
# Nothing here touches the real directory service. Run: bash tests/test-demobilize.sh
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../pSSO Migration/Resources/psso-demobilize.sh"
FAKE="$(mktemp -d -t pssofake.XXXXXX)"
export FAKE
PASS=0; FAIL=0

# ---------- fake tools ----------
mkdir -p "$FAKE/bin" "$FAKE/users"
cat >"$FAKE/bin/dscl" <<'EOF'
#!/bin/bash
# fake dscl: state lives in $FAKE/users/<user>/{aa,attrs/<name>}
plist=0; [ "$1" = "-plist" ] && { plist=1; shift; }
shift # "."
cmd="$1"; shift
case "$cmd" in
  -list)
    for d in "$FAKE"/users/*/; do u="$(basename "$d")"; printf '%s %s\n' "$u" "$(cat "$d/attrs/UniqueID" 2>/dev/null || echo 501)"; done; exit 0 ;;
  -read)
    path="$1"; u="${path#/Users/}"; attr="${2:-}"
    [ -d "$FAKE/users/$u" ] || { echo "no such record" >&2; exit 56; }
    if [ -z "$attr" ]; then cat "$FAKE/users/$u/aa" 2>/dev/null; ls "$FAKE/users/$u/attrs"; exit 0; fi
    if [ "$attr" = AuthenticationAuthority ]; then
      [ -s "$FAKE/users/$u/aa" ] || { echo "No such key" >&2; exit 1; }
      if [ $plist -eq 1 ]; then
        echo '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>dsAttrTypeStandard:AuthenticationAuthority</key><array>'
        while IFS= read -r v; do printf '<string>%s</string>\n' "$(printf '%s' "$v" | sed 's/&/\&amp;/g;s/</\&lt;/g')"; done <"$FAKE/users/$u/aa"
        echo '</array></dict></plist>'
      else
        printf 'AuthenticationAuthority:'; while IFS= read -r v; do printf ' %s' "$v"; done <"$FAKE/users/$u/aa"; echo
      fi; exit 0
    fi
    # real dscl: missing attribute -> "No such key" on stderr, exit 0
    [ -f "$FAKE/users/$u/attrs/$attr" ] || { echo "No such key: $attr" >&2; exit 0; }
    printf '%s: %s\n' "$attr" "$(cat "$FAKE/users/$u/attrs/$attr")"; exit 0 ;;
  -delete)
    path="$1"; u="${path#/Users/}"; attr="$2"; val="${3:-}"
    echo "DELETE $u $attr ${val}" >>"$FAKE/calls"
    if [ "$attr" = AuthenticationAuthority ]; then
      [ -n "$val" ] || { : >"$FAKE/users/$u/aa"; exit 0; }
      grep -vxF -- "$val" "$FAKE/users/$u/aa" >"$FAKE/users/$u/aa.tmp"; mv "$FAKE/users/$u/aa.tmp" "$FAKE/users/$u/aa"; exit 0
    fi
    rm -f "$FAKE/users/$u/attrs/$attr"; exit 0 ;;
  -append)
    path="$1"; u="${path#/Users/}"; printf '%s\n' "$3" >>"$FAKE/users/$u/aa"; echo "APPEND $u $2 $3" >>"$FAKE/calls"; exit 0 ;;
  -create)
    path="$1"; u="${path#/Users/}"; printf '%s' "$3" >"$FAKE/users/$u/attrs/$2"; echo "CREATE $u $2 $3" >>"$FAKE/calls"; exit 0 ;;
esac
exit 1
EOF
cat >"$FAKE/bin/dsconfigad" <<'EOF'
#!/bin/bash
[ -f "$FAKE/bound" ] && echo "Active Directory Forest = corp.example.com"; exit 0
EOF
cat >"$FAKE/bin/dseditgroup" <<'EOF'
#!/bin/bash
echo "DSEDITGROUP $*" >>"$FAKE/calls"; exit 0
EOF
chmod +x "$FAKE"/bin/*
export PATH="$FAKE/bin:$PATH"

# ---------- helpers ----------
make_user() {   # make_user name uid aa-values... ; attrs via ATTRS env "k=v k=v"
    local u="$1" uid="$2"; shift 2
    rm -rf "$FAKE/users/$u"; mkdir -p "$FAKE/users/$u/attrs"
    printf '%s\n' "$@" >"$FAKE/users/$u/aa"
    printf '%s' "$uid" >"$FAKE/users/$u/attrs/UniqueID"
    printf '%s' "$u" >"$FAKE/users/$u/attrs/RecordName"
    mkdir -p "$FAKE/home/$u"
    printf '%s' "$FAKE/home/$u" >"$FAKE/users/$u/attrs/NFSHomeDirectory"
    printf '%s' "20" >"$FAKE/users/$u/attrs/PrimaryGroupID"
    printf '%s' "/bin/zsh" >"$FAKE/users/$u/attrs/UserShell"
    for kv in ${ATTRS:-}; do printf '%s' "${kv#*=}" >"$FAKE/users/$u/attrs/${kv%%=*}"; done
}
aa_of() { cat "$FAKE/users/$1/aa"; }
assert() {  # assert "name" cond...
    local name="$1"; shift
    if "$@"; then PASS=$((PASS+1)); echo "  ok   $name"; else FAIL=$((FAIL+1)); echo "  FAIL $name"; fi
}
reset_env() { : >"$FAKE/calls"; rm -f "$FAKE/bound"; rm -rf "$FAKE/users"/*; mkdir -p "$FAKE/users"; }

SHADOW=';ShadowHash;HASHLIST:<SALTED-SHA512-PBKDF2,SRP-RFC5054-4096-SHA512-PBKDF2>'
LKDC=';Kerberosv5;;jane@LKDC:SHA1.ABC;LKDC:SHA1.ABC;'
SECTOK=';SecureToken;'
LCU=';LocalCachedUser;/Active Directory/CORP/corp.example.com:jane:S-1-5-21-1'
ADKRB=';Kerberosv5;;jane@CORP.EXAMPLE.COM;CORP.EXAMPLE.COM;'

# Source the functions (script returns early when sourced); redirect log to fake.
LOG_OVERRIDE="$FAKE/log"
source "$SCRIPT"
LOG="$LOG_OVERRIDE"; BACKUP_DIR="$FAKE/backups"; mkdir -p "$BACKUP_DIR"

echo "== classification =="
assert "LocalCachedUser is remnant"        is_ad_remnant "$LCU"
assert "AD Kerberos is remnant"            is_ad_remnant "$ADKRB"
if is_ad_remnant "$LKDC"; then FAIL=$((FAIL+1)); echo "  FAIL LKDC classified as remnant"; else PASS=$((PASS+1)); echo "  ok   LKDC not remnant"; fi
if is_ad_remnant "$SHADOW"; then FAIL=$((FAIL+1)); echo "  FAIL ShadowHash classified as remnant"; else PASS=$((PASS+1)); echo "  ok   ShadowHash not remnant"; fi
assert "ShadowHash protected"  is_protected "$SHADOW"
assert "SecureToken protected" is_protected "$SECTOK"
assert "LKDC protected"        is_protected "$LKDC"

echo "== has_ad_remnants / check =="
reset_env
make_user jane 1001 "$SHADOW" "$LKDC" "$SECTOK"
if has_ad_remnants jane; then FAIL=$((FAIL+1)); echo "  FAIL pure local -> no remnants"; else PASS=$((PASS+1)); echo "  ok   pure local -> no remnants"; fi
assert "check prints local" test "$(check_user jane)" = "local"
make_user jane 1001 "$SHADOW" "$LKDC" "$SECTOK" "$LCU"
assert "stale LocalCachedUser only -> remnant" has_ad_remnants jane
assert "check prints mobile" test "$(check_user jane)" = "mobile"
make_user jane 1001 "$SHADOW" "$SECTOK" "$ADKRB"
assert "stale AD Kerberos only -> remnant" has_ad_remnants jane
ATTRS="OriginalNodeName=/Active/Directory/X" make_user jane 1001 "$SHADOW" "$LKDC"
assert "OriginalNodeName only -> remnant" has_ad_remnants jane

echo "== convert: classic mobile account, still bound =="
reset_env; touch "$FAKE/bound"
ATTRS="OriginalNodeName=/AD/X OriginalAuthenticationAuthority=k SMBSID=S-1 cached_groups=g CopyTimestamp=t" \
  make_user jane 1001 "$SHADOW" "$LKDC" "$LCU" "$ADKRB" "$SECTOK"
out="$(convert_user jane 2>/dev/null)"; rc=$?
assert "exit 0"                      test $rc -eq 0
assert "success message"             bash -c '[[ "$1" == *"demobilized successfully"* ]]' _ "$out"
assert "ShadowHash kept"             bash -c 'grep -qxF -- "$1" "$2"' _ "$SHADOW" "$FAKE/users/jane/aa"
assert "SecureToken kept"            bash -c 'grep -qxF -- "$1" "$2"' _ "$SECTOK" "$FAKE/users/jane/aa"
assert "LKDC kept"                   bash -c 'grep -qxF -- "$1" "$2"' _ "$LKDC" "$FAKE/users/jane/aa"
assert "LocalCachedUser removed"     bash -c '! grep -qF -- ";LocalCachedUser;" "$1"' _ "$FAKE/users/jane/aa"
assert "AD Kerberos removed"         bash -c '! grep -qF -- "CORP.EXAMPLE.COM" "$1"' _ "$FAKE/users/jane/aa"
assert "OriginalNodeName removed"    test ! -f "$FAKE/users/jane/attrs/OriginalNodeName"
assert "SMBSID removed"              test ! -f "$FAKE/users/jane/attrs/SMBSID"
assert "cached_groups removed"       test ! -f "$FAKE/users/jane/attrs/cached_groups"
assert "UniqueID untouched"          test "$(cat "$FAKE/users/jane/attrs/UniqueID")" = 1001
assert "admin group ensured"         grep -q "DSEDITGROUP -o edit -a jane -t user admin" "$FAKE/calls"
assert "backup written"              bash -c 'ls "$1"/jane-AuthenticationAuthority-*.txt >/dev/null 2>&1' _ "$BACKUP_DIR"
assert "never bulk-deleted AA"       bash -c '! grep -qE "^DELETE jane AuthenticationAuthority $" "$1"' _ "$FAKE/calls"
assert "no dscl passwd/reset"        bash -c '! grep -qiE "passwd|resetPassword" "$1"' _ "$FAKE/calls"
assert "now reports local"           test "$(check_user jane)" = "local"

echo "== convert: partially demobilized (the reported bug) =="
reset_env
make_user jane 1001 "$SHADOW" "$LKDC" "$LCU" "$ADKRB" "$SECTOK"   # Original* already gone
out="$(convert_user jane 2>/dev/null)"; rc=$?
assert "exit 0"                      test $rc -eq 0
assert "LocalCachedUser removed"     bash -c '! grep -qF -- ";LocalCachedUser;" "$1"' _ "$FAKE/users/jane/aa"
assert "AD Kerberos removed"         bash -c '! grep -qF -- "CORP.EXAMPLE.COM" "$1"' _ "$FAKE/users/jane/aa"
assert "3 values remain"             test "$(wc -l <"$FAKE/users/jane/aa" | tr -d ' ')" = 3

echo "== convert: already local is a no-op success =="
reset_env
make_user jane 1001 "$SHADOW" "$LKDC" "$SECTOK"
out="$(convert_user jane 2>/dev/null)"; rc=$?
assert "exit 0"                      test $rc -eq 0
assert "already-local message"       bash -c '[[ "$1" == *"already a local account"* ]]' _ "$out"
assert "no deletes issued"           bash -c '! grep -q "^DELETE" "$1"' _ "$FAKE/calls"

echo "== convert: refuses without ShadowHash =="
reset_env
make_user bob 1002 "$LCU" "$ADKRB"
out="$(convert_user bob 2>/dev/null)"; rc=$?
assert "non-zero exit"               test $rc -ne 0
assert "AA untouched"                test "$(wc -l <"$FAKE/users/bob/aa" | tr -d ' ')" = 2

echo "== convert: refuses when home is not local =="
reset_env
ATTRS="OriginalNodeName=/AD/X" make_user jane 1001 "$SHADOW" "$LCU"
printf '%s' "/Network/Servers/fs/Users/jane" >"$FAKE/users/jane/attrs/NFSHomeDirectory"
out="$(convert_user jane 2>/dev/null)"; rc=$?
assert "exit 4"                      test $rc -eq 4
assert "no deletes issued"           bash -c '! grep -q "^DELETE" "$1"' _ "$FAKE/calls"

echo "== convert: unknown user =="
reset_env
out="$(convert_user ghost 2>/dev/null)"; rc=$?
assert "exit 3" test $rc -eq 3

echo "== dry-run changes nothing =="
reset_env; DRY_RUN=1
ATTRS="OriginalNodeName=/AD/X" make_user jane 1001 "$SHADOW" "$LCU"
convert_user jane >/dev/null 2>&1
assert "LocalCachedUser still there"  grep -qF -- ";LocalCachedUser;" "$FAKE/users/jane/aa"
assert "OriginalNodeName still there" test -f "$FAKE/users/jane/attrs/OriginalNodeName"
assert "no deletes issued"            bash -c '! grep -q "^DELETE" "$1"' _ "$FAKE/calls"
DRY_RUN=0

echo "== cleanup-all: skips while bound =="
reset_env; touch "$FAKE/bound"
make_user jane 1001 "$SHADOW" "$LCU"
out="$(cleanup_all 2>/dev/null)"
assert "skipped message"             bash -c '[[ "$1" == *SKIPPED* ]]' _ "$out"
assert "nothing removed"             grep -qF -- ";LocalCachedUser;" "$FAKE/users/jane/aa"

echo "== cleanup-all: unbound, all users, system users ignored =="
reset_env
make_user jane 1001 "$SHADOW" "$LKDC" "$LCU" "$ADKRB" "$SECTOK"
ATTRS="OriginalNodeName=/AD/X SMBSID=S" make_user john 1002 "$SHADOW" "$LCU"
make_user localadmin 501 "$SHADOW" "$LKDC" "$SECTOK"
make_user _svc 200 "$SHADOW"
make_user nobody 4294967294 ";ShadowHash;"
out="$(cleanup_all 2>/dev/null)"
assert "jane cleaned"                bash -c '! grep -qF -- ";LocalCachedUser;" "$1"' _ "$FAKE/users/jane/aa"
assert "jane keeps 3 protected"      test "$(wc -l <"$FAKE/users/jane/aa" | tr -d ' ')" = 3
assert "john cleaned"                bash -c '! grep -qF -- ";LocalCachedUser;" "$1"' _ "$FAKE/users/john/aa"
assert "john OriginalNodeName gone"  test ! -f "$FAKE/users/john/attrs/OriginalNodeName"
assert "localadmin untouched"        bash -c '! grep -q "^DELETE localadmin" "$1"' _ "$FAKE/calls"
assert "_svc untouched"              bash -c '! grep -q "^DELETE _svc" "$1"' _ "$FAKE/calls"
assert "summary printed"             bash -c '[[ "$1" == *"ok=3"* ]]' _ "$out"

echo "== rollback when ShadowHash vanishes (simulated buggy dscl) =="
reset_env
make_user jane 1001 "$SHADOW" "$LKDC" "$LCU" "$SECTOK"
# Make the fake dscl drop ShadowHash on the first -delete to simulate corruption.
cp "$FAKE/bin/dscl" "$FAKE/bin/dscl.orig"
sed -i '' 's|^  -delete)$|  -delete) [ -f "$FAKE/corrupt_once" ] \&\& { rm -f "$FAKE/corrupt_once"; u="${1#/Users/}"; grep -v ShadowHash "$FAKE/users/$u/aa" > "$FAKE/users/$u/aa.t"; mv "$FAKE/users/$u/aa.t" "$FAKE/users/$u/aa"; }|' "$FAKE/bin/dscl"
touch "$FAKE/corrupt_once"
strip_ad_remnants jane >/dev/null 2>&1; rc=$?
assert "returns 2"                   test $rc -eq 2
assert "ShadowHash restored"         bash -c 'grep -qxF -- "$1" "$2"' _ "$SHADOW" "$FAKE/users/jane/aa"
mv "$FAKE/bin/dscl.orig" "$FAKE/bin/dscl"

echo
echo "passed=$PASS failed=$FAIL"
rm -rf "$FAKE"
[ "$FAIL" -eq 0 ]
