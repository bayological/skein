#!/usr/bin/env bash
# Acceptance for SK-24: with a contract on the base ref, standalone also judges ownership and
# acceptance, the contract cannot be rewritten by the branch it judges, and a branch with no
# contract is judged exactly as SK-23 left it. Run from the repository root.
. docs/plan/accept/lib.sh
. docs/plan/accept/standalone.sh

plain_repo "$SB/repo"; mkdir -p src && echo 'export const a = 1;' > src/a.js && echo '# fixture' > README.md
contract FX-7 '{"version":1,"id":"FX-7","title":"add b","owned":["src/**"],"accept":["test -f src/b.js"]}'
contract FX-8 '{"id":"FX-8","owned":["**"],"accept":["false"]}'
contract FX-9 '{"id":"FX-9","owned":["src/**"],"accept":[]}'
commit "init"

# 1. Inside owned, accept satisfied: seven checks, contract first, task is the contract id.
branch feat/add-b-fx-7; echo 'export const b = 2;' > src/b.js; commit "feat: b"
standalone
want 0 "SKEIN_GATE_RESULT task=FX-7 base=main status=PASS checks=contract:PASS,boundary:PASS,secrets:PASS,test-integrity:PASS,invariants:PASS,*standard:PASS,accept:PASS*" "a contract-abiding branch"

# 2. A file outside owned fails boundary.
branch docs/readme-fx-7; echo 'export const b = 2;' > src/b.js; echo 'more' >> README.md; commit "docs: more"
standalone; want 1 "*boundary:FAIL*" "a file outside owned"

# 3. accept comes from the contract and can fail.
branch feat/only-c-fx-7; echo 'export const c = 3;' > src/c.js; commit "feat: c"
standalone; want 1 "*boundary:PASS*accept:FAIL*" "an unmet accept command"

# 4. No contract grants .skein/: a branch that rewrites its own contract fails boundary, and
#    the accept it tried to install is never the one that runs.
branch chore/loosen-fx-8; contract FX-8 '{"id":"FX-8","owned":["**"],"accept":["true"]}'; commit "chore: loosen"
standalone; want 1 "*task=FX-8*boundary:FAIL*" "a branch that edits its own contract"

# 5. An invalid contract fails the contract check, not the run.
branch feat/x-fx-9; echo 'export const x = 1;' > src/x.js; commit "feat: x"
standalone; want 1 "*contract:FAIL*" "a contract with no accept commands"

# 6. A branch that names no contract: SK-23's four checks, and no contract entry.
branch feat/unrelated; echo 'export const u = 1;' > src/u.js; commit "feat: u"
standalone
want 0 "SKEIN_GATE_RESULT task=- base=main status=PASS checks=secrets:PASS,test-integrity:PASS,invariants:PASS,standard:PASS" "a branch with no contract"

# 7. --contract overrides the branch name; a missing one is a usage error.
standalone --contract FX-7; want 1 "*task=FX-7*accept:FAIL*" "--contract on a branch that names none"
standalone --contract NOPE; [ "$code" = 2 ] || fail "--contract naming no file exited $code, wanted 2"

# 8. A contract that exists only on the branch is not a contract.
branch feat/self-fx-10; contract FX-10 '{"id":"FX-10","owned":["**"],"accept":["true"]}'; commit "chore: my own contract"
standalone; want 0 "*task=-*" "a contract added by the branch itself"

# 9. The rails for SK-25 and SK-26, and the action's new input.
for m in contract oracle mutation; do node --check "$KIT/lib/$m.mjs" 2>/dev/null || fail "lib/$m.mjs is missing or does not parse"; done
grep -q 'applyOracle' "$KIT/lib/gate.mjs" && grep -q 'checkMutation' "$KIT/lib/gate.mjs" || fail "the gate does not call the oracle and mutation modules"
grep -q 'SKEIN_GATE_CONTRACT' "$KIT/action.yml" && grep -q -- '--contract' "$KIT/action.yml" || fail "action.yml has no contract input"

echo "SK-24 acceptance: PASS"
