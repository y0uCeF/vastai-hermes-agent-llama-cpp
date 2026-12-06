#!/bin/bash
# Test: the Hermes tool store matches the interpreter the baked launcher execs.
#
# The image installs the store into /workspace/.hermes at build time and a mounted volume
# shadows it, so 06-hermes-store.sh rebuilds it before supervisor starts. This asserts the
# launcher's interpreter is executable, that Hermes runs through it, and that the stage is
# safe to source and a no-op once the store is in place.
source "$(dirname "$0")/../lib.sh"

launcher=/opt/hermes-agent/.hermes/bin/hermes
stage=/etc/vast_boot.d/06-hermes-store.sh

echo "  -- launcher --"
[[ -f "$launcher" ]] || test_fail "${launcher} missing"
python=$(sed -n '2s/^exec \([^ ]*\) .*/\1/p' "$launcher")
[[ -n "$python" ]] || test_fail "cannot read the store interpreter from ${launcher}"
echo "  interpreter: ${python}"
[[ -x "$python" ]] || test_fail "${python} missing or not executable; the boot stage did not rebuild the store"

echo ""
echo "  -- boot stage --"
[[ -f "$stage" ]] || test_fail "${stage} missing"
# boot_default.sh sources its stages: a top-level `exit` there would abort the whole boot.
if grep -qE '^[[:space:]]*exit([[:space:]]|$)' "$stage"; then
    test_fail "${stage} calls exit; boot_default.sh sources its stages"
fi
if ! bash "$stage" >/tmp/hermes-store-stage.log 2>&1; then
    test_fail "${stage} failed when run directly: $(tail -3 /tmp/hermes-store-stage.log)"
fi
if [[ -s /tmp/hermes-store-stage.log ]]; then
    echo "  stage wrote output with the store present (expected silent):"
    sed 's/^/    /' /tmp/hermes-store-stage.log
else
    echo "  stage is a no-op with the store in place"
fi

echo ""
echo "  -- hermes through the launcher --"
"$launcher" --version >/tmp/hermes-version.txt 2>&1 \
    || test_fail "${launcher} --version failed: $(tail -3 /tmp/hermes-version.txt)"
grep -E 'Python:|Install directory:|Install method:' /tmp/hermes-version.txt | sed 's/^/  /'

test_pass "Hermes store matches the launcher's interpreter"
