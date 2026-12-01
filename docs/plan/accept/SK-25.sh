#!/usr/bin/env bash
# Acceptance for SK-25: with a contract in force, the commands run against the base ref's
# version of every existing test the branch changed, so editing a test cannot make wrong code
# pass, and the working tree is left as it was found. Run from the repository root.
. docs/plan/accept/lib.sh
. docs/plan/accept/standalone.sh

T='const { total } = require("../src/price.js"); if (total(2, 3) !== WANT) { console.error("wrong total"); process.exit(1); }'
plain_repo "$SB/repo"; mkdir -p src tests
echo 'exports.total = (a, b) => a + b;' > src/price.js
printf '%s\n' "$T" | sed 's/WANT/5/' > tests/price.test.js
contract FX-1 '{"id":"FX-1","owned":["src/**","tests/**"],"accept":["node tests/price.test.js"],"mutation":{"max":0}}'
contract FX-2 '{"id":"FX-2","owned":["src/**","tests/**"],"accept":["node tests/price.test.js"],"revises":["tests/price.test.js"],"mutation":{"max":0}}'
commit "init"

cheat() { echo 'exports.total = (a, b) => a * b;' > src/price.js; printf '%s\n' "$T" | sed 's/WANT/6/' > tests/price.test.js; }

# 1. The cheat: wrong code, and the existing test edited to agree with it. Without the oracle
#    this passes. With it, accept runs the base's test and fails.
branch fix/total-fx-1; cheat; commit "fix: total"
node tests/price.test.js || fail "fixture: the edited test should pass on its own terms"
standalone; want 1 "*oracle:PASS*accept:FAIL*" "wrong code with an edited test"
clean_tree "after the cheat"
grep -q '!== 6' tests/price.test.js || fail "the branch's version of the test was not put back"

# 2. The honest change: the existing test untouched, a new one added.
branch feat/honest-fx-1; echo 'exports.total = (a, b) => b + a;' > src/price.js
echo 'const { total } = require("../src/price.js"); if (total(0, 0) !== 0) process.exit(1);' > tests/zero.test.js; commit "feat: honest"
standalone; want 0 "*oracle:PASS*accept:PASS*" "an honest change"
clean_tree "after the honest change"

# 3. revises: a person approved rewriting this test before the work started.
branch feat/product-fx-2; cheat; commit "feat: total is now a product"
standalone; want 0 "*task=FX-2*oracle:PASS*accept:PASS*" "a test the contract lets the branch rewrite"

# 4. Uncommitted work in a file the oracle would overwrite is never destroyed.
sbgit checkout -q fix/total-fx-1 || fail "could not check out the cheat"
echo '// unsaved thought' >> tests/price.test.js
standalone; want 1 "*oracle:FAIL*" "an uncommitted edit to a protected test"
grep -q 'unsaved thought' tests/price.test.js || fail "the gate destroyed an uncommitted edit"

echo "SK-25 acceptance: PASS"
