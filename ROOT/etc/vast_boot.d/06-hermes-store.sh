#!/bin/bash
# Rebuild the Hermes tool store when a volume shadows the copy baked into the image.
#
# The image installs Hermes with HERMES_HOME=/workspace/.hermes, so install.sh pins the
# store interpreter at /workspace/.hermes/tools/python-<pin>/bin/python3 and every
# launcher in /opt/hermes-agent/.hermes/bin execs that absolute path. A volume mounted at
# /workspace replaces that directory: on an empty volume, or one written by an older
# Hermes pin, the launcher points at a missing interpreter, hermes dies with
# "exec: ...: not found" before any of its own code (PM included) runs, and supervisor
# restart-loops hermes-agent and hermes-gateway forever.
#
# PM is stdlib-only, so the image's system python3 can rebuild the store from outside.
# --tools-only provisions the tool closure the launcher needs and stops before the venv
# sync, which Hermes' lazy installer owns at launch; chromium and cua-driver are desktop
# optional defaults these services never use.
#
# boot_default.sh sources its stages, so nothing here may exit the boot shell.

hermes_launcher=/opt/hermes-agent/.hermes/bin/hermes

# The interpreter the launcher pins: line 2 is `exec <absolute python> -I -c ...`.
launcher_python() {
    [[ -r "$hermes_launcher" ]] || return 1
    sed -n '2s/^exec \([^ ]*\) .*/\1/p' "$hermes_launcher"
}

ensure_hermes_store() {
    local python home

    python=$(launcher_python) || {
        echo "hermes-store: ${hermes_launcher} is missing; nothing to repair"
        return 0
    }

    # The store is in place: nothing to do, including the case where it survived a restart.
    if [[ -n "$python" && -x "$python" ]]; then
        return 0
    fi

    # Repair the home the launcher actually execs, not the one this stage's environment names.
    home=${python%/tools/*}
    if [[ -z "$python" || "$home" == "$python" ]]; then
        echo "hermes-store: cannot read the store path from ${hermes_launcher}; skipping"
        return 0
    fi

    echo "hermes-store: ${python} is missing (a volume is shadowing the image's store); rebuilding ${home}/tools"
    mkdir -p "$home"

    if ( cd /opt/hermes-agent && PYTHONPATH=/opt/hermes-agent HERMES_HOME="$home" \
            python3 -m pm.cli install --tools-only --without chromium --without cua-driver ); then
        if [[ -x "$python" ]]; then
            echo "hermes-store: store ready"
        else
            echo "hermes-store: pm install finished but ${python} is still missing"
        fi
    else
        echo "hermes-store: pm install failed; hermes-agent and hermes-gateway will restart-loop until it succeeds"
    fi

    return 0
}

ensure_hermes_store
