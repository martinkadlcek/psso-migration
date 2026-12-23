#!/bin/bash

#########################################
# Platform SSO Detection Helper
# Called by the Swift GUI app
# Outputs JSON for easy parsing
#########################################

USER_NAME="$(id -un)"

check_platform_sso_profile() {
    local profile_output
    profile_output=$(system_profiler SPConfigurationProfileDataType 2>/dev/null)
    
    if echo "$profile_output" | grep -qi "com.microsoft.CompanyPortalMac.ssoextension"; then
        echo "true"
        return
    fi
    
    if echo "$profile_output" | grep -qi "PlatformSSO" && echo "$profile_output" | grep -qi "extensiblesso"; then
        echo "true"
        return
    fi
    
    echo "false"
}

check_ad_bound() {
    local domain
    domain=$(dscl localhost -list "/Active Directory" 2>/dev/null | head -1)
    [[ -n "$domain" ]] && echo "true" || echo "false"
}

check_mobile_account() {
    # "mobile" means the account still needs demobilization. Delegates to
    # psso-demobilize.sh --check (same Resources folder) so the app and the
    # conversion script always agree on what an AD remnant is:
    #   * OriginalNodeName / OriginalAuthenticationAuthority present, or
    #   * AuthenticationAuthority still carries ;LocalCachedUser; or a
    #     non-LKDC ;Kerberosv5; value (these block Platform SSO password sync
    #     with OpenDirectory error 5200 even after the Mac is unbound).
    local demob
    demob="$(dirname "$0")/psso-demobilize.sh"
    if [[ -f "$demob" ]]; then
        local verdict
        verdict=$(/bin/bash "$demob" --check "$USER_NAME" 2>/dev/null)
        case "$verdict" in
            mobile) echo "true"; return ;;
            local)  echo "false"; return ;;
        esac
    fi

    # Inline fallback (same rules).
    local orig_node orig_auth aa
    orig_node=$(dscl . -read "/Users/$USER_NAME" OriginalNodeName 2>/dev/null)
    [[ -n "$orig_node" ]] && { echo "true"; return; }
    orig_auth=$(dscl . -read "/Users/$USER_NAME" OriginalAuthenticationAuthority 2>/dev/null)
    [[ -n "$orig_auth" ]] && { echo "true"; return; }
    aa=$(dscl . -read "/Users/$USER_NAME" AuthenticationAuthority 2>/dev/null)
    if echo "$aa" | grep -q ';LocalCachedUser;'; then echo "true"; return; fi
    if echo "$aa" | tr ' ' '\n' | grep '^;Kerberosv5;' | grep -qv 'LKDC:'; then echo "true"; return; fi
    echo "false"
}

check_entra_enrolled() {
    local sso_output
    sso_output=$(/usr/bin/app-sso platform -s 2>/dev/null)

    # Primary: explicit registration completion (works across macOS 14/15/26 output formats)
    if echo "$sso_output" | grep -qiE "RegistrationCompleted[[:space:]]*[=:][[:space:]]*(1|true)"; then
        echo "true"
        return
    fi

    # Also catch JSON-style output (macOS 26 may use different serialisation)
    if echo "$sso_output" | grep -qi '"registrationCompleted"[[:space:]]*:[[:space:]]*true'; then
        echo "true"
        return
    fi

    # NOTE: The former "legacy check" (Configuration: present without (null)) has been removed.
    # It caused false positives when the Platform SSO profile was deployed by MDM but the user
    # had not yet completed the registration dialog — the profile configuration is present but
    # RegistrationCompleted is still 0. We now require the explicit RegistrationCompleted flag.

    echo "false"
}

# Output JSON status
output_json_status() {
    cat << JSON
{
    "platformSSOProfileInstalled": $(check_platform_sso_profile),
    "adBound": $(check_ad_bound),
    "mobileAccount": $(check_mobile_account),
    "entraEnrolled": $(check_entra_enrolled)
}
JSON
}

case "$1" in
    --json) output_json_status ;;
    *)      echo "Usage: $0 --json" >&2; exit 64 ;;
esac
