#!/usr/bin/env bash
# Acceptance for SK-26: with a contract in force and accept green, a new test that would not
# notice the new code being broken fails the mutation check, a real test passes it, and the
# working tree is left as it was found. Run from the repository root.
. docs/plan/accept/lib.sh
. docs/plan/accept/standalone.sh

plain_repo "$SB/repo"; mkdir -p src tests; echo 'exports.a = 1;' > src/a.js
contract FX-1 '{"id":"FX-1","owned":["src/**","tests/**"],"accept":["node tests/limit.test.js"]}'
contract FX-2 '{"id":"FX-2","owned":["src/**","tests/**"],"accept":["true"]}'
commit "init"

code_under_test() { echo 'exports.allowed = (n) => n >= 18 && n < 65;' > src/limit.js; }

# 1. A test that checks both sides of each boundary catches the mutants.
branch feat/limit-fx-1; code_under_test
cat > tests/limit.test.js <<'JS'
const { allowed } = require("../src/limit.js");
const want = [[17, false], [18, true], [64, true], [65, false]];
for (const [n, ok] of want) if (allowed(n) !== ok) { console.error("wrong for " + n); process.exit(1); }
JS
commit "feat: limit, tested"
before="$(cat src/limit.js)"
standalone; want 0 "*accept:PASS*mutation:PASS*" "a real test"
clean_tree "after a passing mutation run"
[ "$(cat src/limit.js)" = "$before" ] || fail "the source file was left mutated"

# 2. A test that only loads the module: accept is green, and that is not evidence.
branch feat/hollow-fx-1; code_under_test
echo 'require("../src/limit.js");' > tests/limit.test.js; commit "feat: limit, hollow test"
standalone; want 1 "*accept:PASS*mutation:FAIL*" "a test that asserts nothing"
printf '%s\n' "$out" | grep -q 'survived: src/limit.js:1' || fail "the survivor's file and line were not named: $(last)"
clean_tree "after a failing mutation run"
[ "$(cat src/limit.js)" = "$before" ] || fail "the source file was left mutated"

# 3. Nothing to mutate passes: only prose and a test changed.
branch docs/notes-fx-2; echo 'if a >= b && c' > src/notes.md; echo 'process.exit(0);' > tests/n.test.js; commit "docs: notes"
standalone; want 0 "*task=FX-2*mutation:PASS*" "a diff with no mutable line"

echo "SK-26 acceptance: PASS"
