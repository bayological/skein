#!/usr/bin/env bash
# Acceptance for SK-23: `lib/gate.mjs --standalone` judges a branch in a repository that has
# never heard of skein (no .skein/, no plan, no brief), reads its rules from the base ref so
# the branch under judgment cannot loosen them, and `action.yml` wraps exactly that for a
# GitHub pull request. Nothing here reaches GitHub: the Actions environment is simulated with
# the variables a runner sets. Run from the repository root.
. docs/plan/accept/lib.sh

GATE="$KIT/lib/gate.mjs"
unset GITHUB_BASE_REF GITHUB_HEAD_REF GITHUB_STEP_SUMMARY

R="$SB/plain"; mkdir -p "$R/src" && cd "$R" || fail "no repo"
git init -q -b main && echo 'export const a = 1;' > src/a.js \
  && sbgit add -A && sbgit commit -qm "init" || fail "could not build the plain repo"

branch() { sbgit checkout -q main && sbgit checkout -q -b "$1" || fail "could not branch $1"; }
commit() { sbgit add -A && sbgit commit -qm "$1" || fail "could not commit: $1"; }
standalone() { out="$(node "$GATE" --standalone "$@" 2>&1)"; code=$?; line="$(printf '%s\n' "$out" | grep '^SKEIN_GATE_RESULT')"; }
last() { printf '%s\n' "$out" | strip | tail -1; }

# 1. A clean change in a repository with no .skein/ and no plan passes, on four checks.
branch clean; echo 'export const b = 2;' > src/b.js; commit "feat: b"
standalone
[ "$code" = 0 ] || fail "a clean branch in a plain repo exited $code: $(last)"
[ "$line" = "SKEIN_GATE_RESULT task=- base=main status=PASS checks=secrets:PASS,test-integrity:PASS,invariants:PASS,standard:PASS" ] \
  || fail "unexpected result line for a clean branch: $line"

# 2. A weakened test fails test-integrity, and the commands after it are skipped. The token is
#    assembled here so this script never carries it (AGENTS.md rule 17).
branch weakened; printf 'it%sskip("adds", () => {});\n' . > src/a.test.js; commit "test: later"
standalone
[ "$code" = 1 ] || fail "a skipped test exited $code, wanted 1"
case "$line" in *"status=FAIL"*"test-integrity:FAIL"*"standard:SKIP"*) ;; *) fail "a skipped test was not caught: $line" ;; esac

# 3. A committed credential fails secrets.
branch leaked; printf 'const k = "AKIA%s";\n' ABCDEFGHIJKLMNOP > src/k.js; commit "feat: k"
standalone
case "$code:$line" in 1:*"secrets:FAIL"*) ;; *) fail "a committed key was not caught (exit $code): $line" ;; esac

# 4. The rules come from the base ref. A branch that deletes a rule and then breaks it is
#    still judged by the rule, and the missing plan is not an error.
sbgit checkout -q main && mkdir -p .skein \
  && printf '%s\n' '{"version":1,"standard":["true"],"invariants":[{"name":"no-marker","pattern":"FIXME-NOW"}]}' > .skein/config.json
commit "chore: rules"
branch loosened; printf '%s\n' '{"version":1,"standard":["true"]}' > .skein/config.json
echo 'export const c = 3; // ok' > src/c.js; echo 'export const d = "FIXME-NOW";' > src/d.js; commit "feat: c and d"
standalone
case "$code:$line" in 1:*"invariants:FAIL"*) ;; *) fail "a branch loosened its own rules and passed (exit $code): $line" ;; esac

# 5. Standalone has no task: a task id, or a check that needs one, is a usage error.
standalone FX-01;          [ "$code" = 2 ] || fail "--standalone with a task id exited $code, wanted 2"
standalone --only boundary; [ "$code" = 2 ] || fail "--standalone --only boundary exited $code, wanted 2"

# 6. On a runner: the base is origin/<GITHUB_BASE_REF>, and the job summary gets the verdict.
sbgit update-ref refs/remotes/origin/main main && sbgit checkout -q weakened || fail "could not fake origin/main"
export GITHUB_BASE_REF=main GITHUB_STEP_SUMMARY="$SB/summary.md"; : > "$GITHUB_STEP_SUMMARY"
standalone
case "$line" in *"base=origin/main status=FAIL"*) ;; *) fail "GITHUB_BASE_REF was not honoured: $line" ;; esac
grep -q 'test-integrity' "$GITHUB_STEP_SUMMARY" && grep -q 'FAIL' "$GITHUB_STEP_SUMMARY" \
  || fail "the job summary does not report the failing check: $(cat "$GITHUB_STEP_SUMMARY")"
unset GITHUB_BASE_REF GITHUB_STEP_SUMMARY

# 7. A base that was never fetched exits 2 and says how to fetch it on a runner.
standalone --base no-such-ref
[ "$code" = 2 ] || fail "an unknown base exited $code, wanted 2"
printf '%s\n' "$out" | grep -q 'fetch-depth' || fail "an unknown base did not mention fetch-depth: $(last)"

# 8. The action is a composite one that runs this kit's gate, standalone, from its own path.
A="$KIT/action.yml"
[ -f "$A" ] || fail "no action.yml at the repository root"
grep -Eq "using:[[:space:]]*[\"']?composite" "$A" || fail "action.yml is not a composite action"
grep -q 'GITHUB_ACTION_PATH' "$A" || fail "action.yml does not run the gate from GITHUB_ACTION_PATH"
grep -q -- '--standalone' "$A" || fail "action.yml does not pass --standalone"

echo "SK-23 acceptance: PASS"
