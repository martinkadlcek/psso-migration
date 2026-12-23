#!/bin/bash
#
# psso-disconnect.sh -- remove the Active Directory binding from this Mac
# ---------------------------------------------------------------------------
# Run as root. Uses no domain credentials: the unbind is local and the
# computer record stays in Active Directory, where an administrator can
# delete it later.
#
#   1. dsconfigad -leave           (documented local unbind)
#   2. dsconfigad -force -remove   only if the Mac is still bound; dsconfigad
#                                  insists on a user name and password here but
#                                  does not check them, so placeholders are used
#   3. psso-demobilize.sh --cleanup-all removes leftovers from all accounts
#
# Exits 0 only when the Mac is verified to be unbound.

# shellcheck source=psso-demobilize.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/psso-demobilize.sh"

restart_directory_service() {
    killall opendirectoryd 2>/dev/null
    sleep "${SETTLE_SECONDS:-2}"
}

disconnect() {
    if is_ad_bound; then
        log "disconnect: leaving the domain"
        dsconfigad -leave </dev/null >>"$LOG" 2>&1
        restart_directory_service
    fi
    if is_ad_bound; then
        log "disconnect: still bound, forcing local removal"
        dsconfigad -force -remove -username none -password none </dev/null >>"$LOG" 2>&1
        restart_directory_service
    fi
    if is_ad_bound; then
        log "disconnect: FAILED, the Mac is still bound"
        echo "The Mac is still bound to Active Directory. See $LOG" >&2
        return 1
    fi
    log "disconnect: unbound"
    cleanup_all
}

if [ "${BASH_SOURCE[0]}" != "$0" ]; then
    return 0   # sourced (tests)
fi

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: must run as root" >&2
    exit 1
fi
prepare_dirs
disconnect
