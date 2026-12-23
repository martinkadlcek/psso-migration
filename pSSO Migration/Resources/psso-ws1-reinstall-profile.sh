#!/bin/bash
#
# psso-ws1-reinstall-profile.sh -- ask Workspace ONE Intelligent Hub to install
# the Platform SSO profile again. Run as root. Used when MDMProvider is
# "workspaceone".

HUBCLI="/usr/local/bin/hubcli"

# Prints the ID of the first profile whose name looks like Platform SSO.
find_profile_id() {   # find_profile_id <json file>
    local i=0 name
    while name="$(plutil -extract "Profiles.$i.Name" raw -o - "$1" 2>/dev/null)"; do
        if printf '%s' "$name" | grep -qiE 'platform ?sso|extensiblesso'; then
            plutil -extract "Profiles.$i.Id" raw -o - "$1"
            return
        fi
        i=$((i+1))
    done
    return 1
}

reinstall_profile() {
    [ -x "$HUBCLI" ] || { echo "hubcli not found at $HUBCLI" >&2; return 1; }
    local json id
    json="$(mktemp -t psso-profiles)" || return 1
    "$HUBCLI" profiles --list --json >"$json" 2>/dev/null
    id="$(find_profile_id "$json")"
    rm -f "$json"
    [ -n "$id" ] || { echo "No Platform SSO profile is assigned to this Mac" >&2; return 1; }
    "$HUBCLI" profiles --install "$id"
}

if [ "${BASH_SOURCE[0]}" != "$0" ]; then
    return 0   # sourced (tests)
fi
reinstall_profile
