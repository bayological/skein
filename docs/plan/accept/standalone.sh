#!/usr/bin/env bash
# Shared by the acceptance scripts for the standalone gate (SK-24, SK-25, SK-26). Sourced
# after lib.sh, from the repository root. Builds plain repositories that never ran skein init
# and drives lib/gate.mjs --standalone on them. Nothing here reaches GitHub.
GATE="$KIT/lib/gate.mjs"
unset GITHUB_BASE_REF GITHUB_HEAD_REF GITHUB_STEP_SUMMARY SKEIN_BRANCH

# plain_repo <dir>: an empty repository on main, and cd into it.
plain_repo() { mkdir -p "$1" && cd "$1" && git init -q -b main || fail "could not make $1"; }
# contract <id> <json>: write .skein/contracts/<id>.json in the checked-out tree.
contract() { mkdir -p .skein/contracts && printf '%s\n' "$2" > ".skein/contracts/$1.json"; }
branch() { sbgit checkout -q main && sbgit checkout -q -b "$1" || fail "could not branch $1"; }
commit() { sbgit add -A && sbgit commit -qm "$1" || fail "could not commit: $1"; }
# standalone [args]: run the gate; sets $out, $code and $line (the result line).
standalone() { out="$(node "$GATE" --standalone "$@" 2>&1)"; code=$?; line="$(printf '%s\n' "$out" | grep '^SKEIN_GATE_RESULT')"; }
last() { printf '%s\n' "$out" | strip | tail -1; }
# want <exit code> <glob over the result line> <what went wrong>
want() { [ "$code" = "$1" ] || fail "$3: exit $code, wanted $1: $(last)"; case "$line" in $2) ;; *) fail "$3: $line" ;; esac; }
clean_tree() { [ -z "$(git status --porcelain)" ] || fail "$1: the gate left the working tree dirty: $(git status --porcelain | head -3)"; }
