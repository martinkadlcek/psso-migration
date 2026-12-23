#!/bin/bash
#
# psso-demobilize.sh  --  Active Directory -> Entra ID Platform SSO migration
# ---------------------------------------------------------------------------
# Converts AD mobile accounts into pure local accounts and removes every
# Active Directory remnant that would otherwise stop Platform SSO from syncing
# the password (Company Portal "authentication required" shaking with
# OpenDirectory error 5200 - "Authentication server could not be contacted").
#
# Bundled inside pSSO Migration.app (Contents/Resources) and also usable as a
# standalone MDM script / pkg postinstall. Must run as root.
#
# MODES
#   --convert <user>   Full demobilization of ONE account. Works whether the Mac
#                      is still bound to AD or already unbound (the wizard runs
#                      it before the unbind step).
#   --cleanup-all      Post-unbind pass over EVERY local account (UID >= 500):
#                      strips stale AD AuthenticationAuthority values and mobile
#                      account attributes. Skips while the Mac is still bound.
#                      Never fails (always exits 0) - safe as a postinstall.
#   --check <user>     Prints "mobile" if ANY AD remnant is present, "local"
#                      otherwise. Exit 0 either way; exit 3 if user not found.
#   --dry-run          May precede any mode: log what would change, change nothing.
#
# WHAT IS REMOVED
#   * AuthenticationAuthority values  ;LocalCachedUser;...  and network
#     ;Kerberosv5;...@<AD.REALM>  (anything Kerberosv5 that is NOT LKDC)
#   * Mobile-account attributes: OriginalNodeName, OriginalAuthenticationAuthority,
#     OriginalHomeDirectory, SMB*, cached_groups, cached_auth_policy,
#     PrimaryNTDomain, AppleMetaRecordName, CopyTimestamp, MCXFlags, MCXSettings,
#     PasswordPolicyOptions
#
# ===========================================================================
#  SAFETY CONTRACT  --  READ BEFORE EDITING
#  * NEVER changes a password and NEVER touches a keychain. ShadowHash stays,
#    so login and keychains keep unlocking with the SAME password.
#  * ;ShadowHash;  ;SecureToken;  and the machine-local LKDC Kerberos entry are
#    PROTECTED and never deleted. Losing SecureToken breaks FileVault/bootstrap.
#  * AltSecurityIdentities is NEVER touched - it carries the PlatformSSO
#    registration on migrated Macs.
#  * A password RESET without the old password (sysadminctl -resetPasswordFor,
#    dscl passwd ...) is the ONLY thing that destroys a keychain. DO NOT add
#    any such call here. Platform SSO performs a normal password CHANGE later
#    that re-wraps the keychain automatically.
#  * Every conversion backs up AuthenticationAuthority first and restores it
#    if ShadowHash is missing afterwards.
# ===========================================================================

LOG="/var/log/psso-migration.log"
BACKUP_DIR="/Library/Application Support/pSSO Migration/backups"
DRY_RUN=0

# --- logging ---------------------------------------------------------------
log() {
    local line
    line="$(date '+%Y-%m-%d %H:%M:%S') $*"
    printf '%s\n' "$line" >>"$LOG" 2>/dev/null
    printf '%s\n' "$line" >&2
}

prepare_dirs() {
    touch "$LOG" 2>/dev/null
    mkdir -p "$BACKUP_DIR" 2>/dev/null && chmod 700 "$BACKUP_DIR" 2>/dev/null
}

run() {   # run "$@" unless dry-run
    if [ "$DRY_RUN" -eq 1 ]; then
        log "  (dry-run) $*"
        return 0
    fi
    "$@"
}

# --- state queries ----------------------------------------------------------
is_ad_bound() {
    dsconfigad -show 2>/dev/null | grep -qi 'Active Directory Forest'
}

user_exists() {
    [ -n "$(dscl . -read "/Users/$1" RecordName 2>/dev/null)" ]
}

# Prints AuthenticationAuthority values one per line (values may contain spaces).
get_aa_values() {
    local user="$1" plist v i=0
    plist="$(mktemp -t aa.XXXXXX)" || return 1
    if ! dscl -plist . -read "/Users/$user" AuthenticationAuthority >"$plist" 2>/dev/null; then
        rm -f "$plist"; return 1
    fi
    while v="$(plutil -extract "dsAttrTypeStandard:AuthenticationAuthority.$i" raw -o - "$plist" 2>/dev/null)"; do
        printf '%s\n' "$v"; i=$((i+1))
    done
    rm -f "$plist"; return 0
}

is_ad_remnant() {   # AuthenticationAuthority value that belongs to AD
    case "$1" in
        ";LocalCachedUser;"*) return 0 ;;
        ";Kerberosv5;"*) case "$1" in *LKDC:*) return 1 ;; *) return 0 ;; esac ;;
    esac
    return 1
}

is_protected() {    # values that must NEVER be deleted
    case "$1" in ";ShadowHash;"*|";SecureToken;"*|*LKDC:*) return 0 ;; esac
    return 1
}

has_shadow_hash() {
    get_aa_values "$1" | grep -q '^;ShadowHash;'
}

# Attributes that only exist on AD mobile accounts.
MOBILE_ATTRS=(
    OriginalNodeName OriginalAuthenticationAuthority OriginalHomeDirectory
    SMBSID SMBPrimaryGroupSID SMBGroupRID SMBScriptPath SMBPasswordLastSet
    SMBHome SMBHomeDrive SMBLogonTime SMBLogoffTime
    cached_groups cached_auth_policy PrimaryNTDomain AppleMetaRecordName
    CopyTimestamp MCXFlags MCXSettings PasswordPolicyOptions
)

# NOTE: dscl exits 0 and prints "No such key" on stderr for a missing attribute,
# so presence is decided by non-empty stdout, never by the exit status.
has_attr() {
    [ -n "$(dscl . -read "/Users/$1" "$2" 2>/dev/null)" ]
}

# Returns 0 when ANY AD remnant is present on the account.
has_ad_remnants() {
    local user="$1" v
    has_attr "$user" OriginalNodeName && return 0
    has_attr "$user" OriginalAuthenticationAuthority && return 0
    while IFS= read -r v; do
        is_ad_remnant "$v" && return 0
    done < <(get_aa_values "$user")
    return 1
}

# --- core: strip AD authority values + mobile attributes from one user -----
# Returns: 0 clean/converted, 1 skipped (no ShadowHash), 2 remnants still present
strip_ad_remnants() {
    local user="$1" v still=0
    local -a values=() remove=()

    while IFS= read -r v; do
        values+=("$v"); is_ad_remnant "$v" && remove+=("$v")
    done < <(get_aa_values "$user")

    local -a attrs_present=()
    local a
    for a in "${MOBILE_ATTRS[@]}"; do
        has_attr "$user" "$a" && attrs_present+=("$a")
    done

    if [ "${#remove[@]}" -eq 0 ] && [ "${#attrs_present[@]}" -eq 0 ]; then
        log "[$user] OK - already a pure local account."
        return 0
    fi

    if [ "${#values[@]}" -gt 0 ] && ! has_shadow_hash "$user"; then
        log "[$user] SKIP - no local ShadowHash; conversion would lock the account."
        return 1
    fi

    # Backup: one AuthenticationAuthority value per line, plus the full record.
    local stamp bk
    stamp="$(date '+%Y%m%d-%H%M%S')"
    bk="$BACKUP_DIR/${user}-AuthenticationAuthority-${stamp}.txt"
    if [ "$DRY_RUN" -eq 0 ]; then
        printf '%s\n' "${values[@]}" >"$bk" 2>/dev/null
        dscl . -read "/Users/$user" >"$BACKUP_DIR/${user}-record-${stamp}.txt" 2>/dev/null
        chmod 600 "$bk" "$BACKUP_DIR/${user}-record-${stamp}.txt" 2>/dev/null
        log "[$user] backup written: $bk"
    fi

    if [ "${#remove[@]}" -gt 0 ]; then
        log "[$user] removing ${#remove[@]} AD AuthenticationAuthority value(s)."
        for v in "${remove[@]}"; do
            if is_protected "$v"; then
                log "[$user]   !! refusing to delete protected value: $v"; continue
            fi
            if run dscl . -delete "/Users/$user" AuthenticationAuthority "$v" 2>>"$LOG"; then
                log "[$user]   removed: $v"
            else
                log "[$user]   FAILED: $v"
            fi
        done
    fi

    if [ "${#attrs_present[@]}" -gt 0 ]; then
        log "[$user] removing mobile-account attributes: ${attrs_present[*]}"
        for a in "${attrs_present[@]}"; do
            run dscl . -delete "/Users/$user" "$a" 2>>"$LOG" || log "[$user]   FAILED to delete $a"
        done
    fi

    [ "$DRY_RUN" -eq 1 ] && return 0

    # POST-CHECK: ShadowHash must survive, else restore the full backup.
    if [ "${#values[@]}" -gt 0 ] && ! has_shadow_hash "$user"; then
        log "[$user] CRITICAL - ShadowHash missing after edit! restoring from $bk"
        while IFS= read -r v; do
            [ -n "$v" ] || continue
            get_aa_values "$user" | grep -qxF -- "$v" && continue
            dscl . -append "/Users/$user" AuthenticationAuthority "$v" 2>>"$LOG"
        done <"$bk"
        return 2
    fi

    while IFS= read -r v; do is_ad_remnant "$v" && still=1; done < <(get_aa_values "$user")
    if [ "$still" -eq 1 ]; then
        log "[$user] WARN - AD authority value still present."
        return 2
    fi
    log "[$user] DONE (password & keychain untouched)."
    return 0
}

# --- mode: --convert -------------------------------------------------------
convert_user() {
    local user="$1"
    if ! user_exists "$user"; then
        log "[$user] ERROR - user record not found."
        echo "ERROR: user not found"; return 3
    fi

    log "[$user] convert: bound=$(is_ad_bound && echo yes || echo no)"

    if ! has_ad_remnants "$user"; then
        # Might still carry harmless leftovers (SMB*, CopyTimestamp...) - tidy them.
        strip_ad_remnants "$user" >/dev/null 2>&1
        log "[$user] already local - nothing to convert."
        echo "Account is already a local account"
        return 0
    fi

    # Preserve the basics we rely on after conversion.
    local home uid gid shell
    home="$(dscl . -read "/Users/$user" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"
    uid="$(dscl . -read "/Users/$user" UniqueID 2>/dev/null | awk '{print $2}')"
    gid="$(dscl . -read "/Users/$user" PrimaryGroupID 2>/dev/null | awk '{print $2}')"
    shell="$(dscl . -read "/Users/$user" UserShell 2>/dev/null | awk '{print $2}')"
    log "[$user] uid=$uid gid=$gid home=$home shell=$shell"

    if [ -n "$home" ] && [ ! -d "$home" ]; then
        log "[$user] ERROR - home directory $home is not on this Mac; refusing to convert."
        echo "ERROR: home directory is not local"; return 4
    fi

    strip_ad_remnants "$user"
    local rc=$?
    if [ "$rc" -eq 1 ]; then
        echo "ERROR: account has no local password hash (ShadowHash); cannot convert safely"
        return 5
    fi

    # Re-assert the essentials so the record is a complete local account.
    [ -n "$home" ]  && run dscl . -create "/Users/$user" NFSHomeDirectory "$home"  2>>"$LOG"
    [ -n "$uid" ]   && run dscl . -create "/Users/$user" UniqueID "$uid"           2>>"$LOG"
    [ -n "$gid" ]   && run dscl . -create "/Users/$user" PrimaryGroupID "$gid"     2>>"$LOG"
    [ -n "$shell" ] && run dscl . -create "/Users/$user" UserShell "$shell"        2>>"$LOG"

    # Keep admin rights (mobile AD admins lose group mapping once AD is gone).
    run dseditgroup -o edit -a "$user" -t user admin 2>>"$LOG" || log "[$user] WARN - could not add to admin group"

    if [ "$rc" -ne 0 ]; then
        echo "WARNING: conversion finished with leftovers - see $LOG"
        return 6
    fi
    echo "Account demobilized successfully"
    return 0
}

# --- mode: --cleanup-all ---------------------------------------------------
cleanup_all() {
    log "=== cleanup-all start (dry-run=$DRY_RUN) ==="
    if is_ad_bound; then
        log "SKIP: Mac is still bound to Active Directory; unbind (dsconfigad -remove) must run first."
        echo "SKIPPED: still bound to AD"
        return 0
    fi

    local line u uid converted=0 skipped=0 warned=0
    while IFS= read -r line; do
        u="${line%% *}"; uid="${line##* }"
        [ -z "$u" ] && continue
        case "$u" in _*|daemon|nobody|root) continue ;; esac
        [ "$uid" -ge 500 ] 2>/dev/null || continue
        strip_ad_remnants "$u"
        case $? in
            0) converted=$((converted+1)) ;;
            1) skipped=$((skipped+1)) ;;
            *) warned=$((warned+1)) ;;
        esac
    done < <(dscl . -list /Users UniqueID 2>/dev/null)

    log "=== cleanup-all done: ok=$converted skipped=$skipped warnings=$warned ==="
    echo "Cleanup finished: ok=$converted skipped=$skipped warnings=$warned"
    return 0
}

# --- mode: --check ---------------------------------------------------------
check_user() {
    local user="$1"
    user_exists "$user" || { echo "unknown"; return 3; }
    if has_ad_remnants "$user"; then echo "mobile"; else echo "local"; fi
    return 0
}

# --- entry -----------------------------------------------------------------
if [ "${BASH_SOURCE[0]}" != "$0" ]; then
    return 0   # sourced (tests) - expose functions only
fi

if [ "$1" = "--dry-run" ]; then DRY_RUN=1; shift; fi

MODE="$1"; shift || true

case "$MODE" in
    --check)
        [ -n "$1" ] || { echo "usage: $0 --check <user>"; exit 64; }
        check_user "$1"; exit $?
        ;;
    --convert|--cleanup-all)
        if [ "$(id -u)" -ne 0 ]; then
            echo "ERROR: must run as root" >&2; exit 1
        fi
        prepare_dirs
        if [ "$MODE" = "--convert" ]; then
            [ -n "$1" ] || { echo "usage: $0 --convert <user>"; exit 64; }
            log "=== convert start user=$1 dry-run=$DRY_RUN ==="
            convert_user "$1"; rc=$?
            log "=== convert done rc=$rc ==="
            exit $rc
        fi
        cleanup_all; exit 0
        ;;
    *)
        echo "Usage: $0 [--dry-run] --convert <user> | --cleanup-all | --check <user>"
        exit 64
        ;;
esac
