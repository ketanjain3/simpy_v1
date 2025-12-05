#!/bin/bash
#============================================================================
# Dialplan Verification Script
#============================================================================
# Verifies that dialplan (extensions.conf) is loaded correctly:
# - Context exists
# - Pattern matching configured
# - Applications are correct
# - Priority sequence is valid
#============================================================================

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

TESTS_PASSED=0
TESTS_FAILED=0

print_header() {
    echo ""
    echo -e "${BLUE}============================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}============================================${NC}"
}

test_pass() {
    echo -e "${GREEN}✓ PASS${NC}: $1"
    ((TESTS_PASSED++))
}

test_fail() {
    echo -e "${RED}✗ FAIL${NC}: $1"
    ((TESTS_FAILED++))
}

test_warn() {
    echo -e "${YELLOW}⚠ WARN${NC}: $1"
}

print_info() {
    echo -e "${BLUE}  ℹ ${NC}$1"
}

# Check if container is running
if ! docker ps | grep -q asterisk; then
    echo -e "${RED}✗ ERROR${NC}: Asterisk container is not running"
    echo "Start with: docker compose up -d"
    exit 1
fi

print_header "Dialplan Verification"

#============================================================================
# Test 1: Dialplan Module Loaded
#============================================================================
echo ""
echo "Test 1: Dialplan Module Status"

MODULE_CHECK=$(docker exec asterisk asterisk -rx "module show like pbx_config.so" 2>/dev/null)
if echo "$MODULE_CHECK" | grep -q "pbx_config.so"; then
    test_pass "Dialplan module (pbx_config.so) is loaded"
else
    test_fail "Dialplan module is not loaded"
fi

#============================================================================
# Test 2: Context Existence
#============================================================================
echo ""
echo "Test 2: Context Configuration"

CONTEXTS=$(docker exec asterisk asterisk -rx "dialplan show" 2>/dev/null)

if echo "$CONTEXTS" | grep -q "\[ Context 'from-internal' \]"; then
    test_pass "Context 'from-internal' exists"
else
    test_fail "Context 'from-internal' not found"
    print_info "Check extensions.conf [from-internal] section"
fi

#============================================================================
# Test 3: Pattern Matching
#============================================================================
echo ""
echo "Test 3: Pattern Matching"

DIALPLAN_OUTPUT=$(docker exec asterisk asterisk -rx "dialplan show from-internal" 2>/dev/null)

if echo "$DIALPLAN_OUTPUT" | grep -q "_XXXX"; then
    test_pass "Pattern '_XXXX' is defined"
else
    test_fail "Pattern '_XXXX' not found"
    print_info "This pattern should match any 4-digit extension"
fi

#============================================================================
# Test 4: Priority Sequence
#============================================================================
echo ""
echo "Test 4: Priority Sequence"

# Check for sequential priorities
if echo "$DIALPLAN_OUTPUT" | grep -q "'_XXXX',1"; then
    test_pass "Priority 1 exists"
else
    test_fail "Priority 1 not found"
fi

if echo "$DIALPLAN_OUTPUT" | grep -q "'_XXXX',2"; then
    test_pass "Priority 2 exists"
else
    test_fail "Priority 2 not found"
fi

if echo "$DIALPLAN_OUTPUT" | grep -q "'_XXXX',3"; then
    test_pass "Priority 3 exists"
else
    test_fail "Priority 3 not found"
fi

# Check for gaps in priorities (4 should exist if we have more steps)
HAS_PRIORITY_4=$(echo "$DIALPLAN_OUTPUT" | grep -c "'_XXXX',4" || echo "0")
HAS_PRIORITY_5=$(echo "$DIALPLAN_OUTPUT" | grep -c "'_XXXX',5" || echo "0")

if [ "$HAS_PRIORITY_4" -gt 0 ]; then
    test_pass "Priority 4 exists"
fi

if [ "$HAS_PRIORITY_5" -gt 0 ]; then
    test_pass "Priority 5 exists"
fi

#============================================================================
# Test 5: Applications
#============================================================================
echo ""
echo "Test 5: Applications Configuration"

# Check for Answer application
if echo "$DIALPLAN_OUTPUT" | grep -q "Answer()"; then
    test_pass "Answer() application is configured"
else
    test_fail "Answer() application not found"
fi

# Check for Dial application
if echo "$DIALPLAN_OUTPUT" | grep -q "Dial("; then
    test_pass "Dial() application is configured"

    # Check if it's using PJSIP
    if echo "$DIALPLAN_OUTPUT" | grep -q "Dial(PJSIP/"; then
        test_pass "Dial() is using PJSIP channel driver"
    else
        test_warn "Dial() may not be using PJSIP"
    fi

    # Check for EXTEN variable
    if echo "$DIALPLAN_OUTPUT" | grep -q '\${EXTEN}'; then
        test_pass "Dial() uses \${EXTEN} variable"
    else
        test_warn "Dial() may not be using \${EXTEN} variable"
    fi
else
    test_fail "Dial() application not found"
fi

# Check for Hangup application
if echo "$DIALPLAN_OUTPUT" | grep -q "Hangup()"; then
    test_pass "Hangup() application is configured"
else
    test_fail "Hangup() application not found"
fi

#============================================================================
# Test 6: Special Extensions
#============================================================================
echo ""
echo "Test 6: Special Extensions"

# Check for invalid extension handler
if echo "$DIALPLAN_OUTPUT" | grep -q "'i'"; then
    test_pass "Invalid extension handler 'i' is configured"
else
    test_warn "Invalid extension handler 'i' not configured"
    print_info "This is optional but recommended"
fi

# Check for timeout extension handler
if echo "$DIALPLAN_OUTPUT" | grep -q "'t'"; then
    test_pass "Timeout extension handler 't' is configured"
else
    test_warn "Timeout extension handler 't' not configured"
    print_info "This is optional but recommended"
fi

#============================================================================
# Test 7: Dialplan Reload Test
#============================================================================
echo ""
echo "Test 7: Dialplan Reload"

RELOAD_OUTPUT=$(docker exec asterisk asterisk -rx "dialplan reload" 2>/dev/null)
if echo "$RELOAD_OUTPUT" | grep -q "Dialplan reloaded"; then
    test_pass "Dialplan reloads without errors"
else
    test_warn "Dialplan reload may have issues"
    print_info "Output: $RELOAD_OUTPUT"
fi

#============================================================================
# Test 8: Specific Extension Matching
#============================================================================
echo ""
echo "Test 8: Extension Matching Test"

# Test if extension 1000 would match
EXT_1000=$(docker exec asterisk asterisk -rx "dialplan show 1000@from-internal" 2>/dev/null)
if echo "$EXT_1000" | grep -q "_XXXX"; then
    test_pass "Extension 1000 matches dialplan pattern"
else
    test_fail "Extension 1000 does not match any pattern"
fi

# Test if extension 1001 would match
EXT_1001=$(docker exec asterisk asterisk -rx "dialplan show 1001@from-internal" 2>/dev/null)
if echo "$EXT_1001" | grep -q "_XXXX"; then
    test_pass "Extension 1001 matches dialplan pattern"
else
    test_fail "Extension 1001 does not match any pattern"
fi

#============================================================================
# Test 9: Dial Application Modules
#============================================================================
echo ""
echo "Test 9: Required Application Modules"

APP_DIAL=$(docker exec asterisk asterisk -rx "module show like app_dial.so" 2>/dev/null)
if echo "$APP_DIAL" | grep -q "app_dial.so"; then
    test_pass "app_dial.so module is loaded"
else
    test_fail "app_dial.so module is not loaded"
fi

APP_STACK=$(docker exec asterisk asterisk -rx "module show like app_stack.so" 2>/dev/null)
if echo "$APP_STACK" | grep -q "app_stack.so"; then
    test_pass "app_stack.so module is loaded (provides Answer, Hangup)"
else
    test_warn "app_stack.so module may not be loaded"
fi

#============================================================================
# Summary
#============================================================================
print_header "Verification Summary"

TOTAL_TESTS=$((TESTS_PASSED + TESTS_FAILED))
echo ""
echo "Tests Passed: $TESTS_PASSED"
echo "Tests Failed: $TESTS_FAILED"
echo "Total Tests:  $TOTAL_TESTS"
echo ""

if [ $TESTS_FAILED -eq 0 ]; then
    echo -e "${GREEN}✓ All dialplan tests passed!${NC}"
    echo ""
    echo "Your dialplan is configured correctly."
    echo ""
    echo "Dialplan Summary:"
    echo "  • Context: from-internal"
    echo "  • Pattern: _XXXX (matches any 4-digit extension)"
    echo "  • Flow: Answer → Dial → Hangup"
    echo ""
    echo "Next steps:"
    echo "  • Configure SIP clients (see SETUP.md)"
    echo "  • Make test calls between extensions"
    echo "  • Watch call flow in CLI:"
    echo "    docker exec -it asterisk asterisk -rvvvvv"
    echo ""
    echo "View full dialplan:"
    echo "  docker exec asterisk asterisk -rx 'dialplan show from-internal'"
    echo ""
    exit 0
else
    echo -e "${RED}✗ Some dialplan tests failed${NC}"
    echo ""
    echo "Common fixes:"
    echo "  • Check configuration: cat asterisk/extensions.conf"
    echo "  • Reload dialplan: docker exec asterisk asterisk -rx 'dialplan reload'"
    echo "  • Check for syntax errors in logs: docker compose logs"
    echo "  • Verify priority sequence (must be 1, 2, 3... with no gaps)"
    echo ""
    exit 1
fi
