#!/bin/bash
#============================================================================
# PJSIP Configuration Verification Script
#============================================================================
# Verifies that PJSIP configuration is loaded correctly:
# - Transport binding
# - Endpoints configured
# - AORs with contacts
# - Authentication objects
# - Codecs enabled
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

print_header "PJSIP Configuration Verification"

#============================================================================
# Test 1: PJSIP Module Loaded
#============================================================================
echo ""
echo "Test 1: PJSIP Module Status"

MODULE_CHECK=$(docker exec asterisk asterisk -rx "module show like res_pjsip.so" 2>/dev/null)
if echo "$MODULE_CHECK" | grep -q "res_pjsip.so"; then
    test_pass "PJSIP module (res_pjsip.so) is loaded"
else
    test_fail "PJSIP module is not loaded"
    print_info "Load with: docker exec asterisk asterisk -rx 'module load res_pjsip.so'"
fi

CHAN_MODULE=$(docker exec asterisk asterisk -rx "module show like chan_pjsip.so" 2>/dev/null)
if echo "$CHAN_MODULE" | grep -q "chan_pjsip.so"; then
    test_pass "PJSIP channel driver (chan_pjsip.so) is loaded"
else
    test_fail "PJSIP channel driver is not loaded"
fi

#============================================================================
# Test 2: Transport Configuration
#============================================================================
echo ""
echo "Test 2: Transport Configuration"

TRANSPORT_OUTPUT=$(docker exec asterisk asterisk -rx "pjsip show transports" 2>/dev/null)
if echo "$TRANSPORT_OUTPUT" | grep -q "transport-udp"; then
    test_pass "Transport 'transport-udp' is configured"

    # Check if it's bound to the correct address
    if echo "$TRANSPORT_OUTPUT" | grep -q "0.0.0.0:5060"; then
        test_pass "Transport is bound to 0.0.0.0:5060"
    else
        test_warn "Transport binding may not be 0.0.0.0:5060"
    fi
else
    test_fail "Transport 'transport-udp' not found"
    print_info "Check pjsip.conf [transport-udp] section"
fi

#============================================================================
# Test 3: Endpoints Configuration
#============================================================================
echo ""
echo "Test 3: Endpoints Configuration"

ENDPOINTS_OUTPUT=$(docker exec asterisk asterisk -rx "pjsip show endpoints" 2>/dev/null)

# Check for endpoint 1000
if echo "$ENDPOINTS_OUTPUT" | grep -q "1000/1000"; then
    test_pass "Endpoint 1000 is configured"
else
    test_fail "Endpoint 1000 not found"
fi

# Check for endpoint 1001
if echo "$ENDPOINTS_OUTPUT" | grep -q "1001/1001"; then
    test_pass "Endpoint 1001 is configured"
else
    test_fail "Endpoint 1001 not found"
fi

# Count total endpoints
ENDPOINT_COUNT=$(echo "$ENDPOINTS_OUTPUT" | grep -c "Endpoint:" || echo "0")
if [ "$ENDPOINT_COUNT" -ge 2 ]; then
    test_pass "Found $ENDPOINT_COUNT endpoints"
else
    test_warn "Expected at least 2 endpoints, found $ENDPOINT_COUNT"
fi

#============================================================================
# Test 4: Endpoint Details - 1000
#============================================================================
echo ""
echo "Test 4: Endpoint 1000 Details"

ENDPOINT_1000=$(docker exec asterisk asterisk -rx "pjsip show endpoint 1000" 2>/dev/null)

# Check context
if echo "$ENDPOINT_1000" | grep -q "context.*from-internal"; then
    test_pass "Endpoint 1000 context is 'from-internal'"
else
    test_fail "Endpoint 1000 context is not set correctly"
fi

# Check codecs
if echo "$ENDPOINT_1000" | grep -q "ulaw"; then
    test_pass "Endpoint 1000 allows ulaw codec"
else
    test_warn "Endpoint 1000 may not have ulaw codec enabled"
fi

if echo "$ENDPOINT_1000" | grep -q "alaw"; then
    test_pass "Endpoint 1000 allows alaw codec"
else
    test_warn "Endpoint 1000 may not have alaw codec enabled"
fi

#============================================================================
# Test 5: Endpoint Details - 1001
#============================================================================
echo ""
echo "Test 5: Endpoint 1001 Details"

ENDPOINT_1001=$(docker exec asterisk asterisk -rx "pjsip show endpoint 1001" 2>/dev/null)

# Check context
if echo "$ENDPOINT_1001" | grep -q "context.*from-internal"; then
    test_pass "Endpoint 1001 context is 'from-internal'"
else
    test_fail "Endpoint 1001 context is not set correctly"
fi

# Check codecs
if echo "$ENDPOINT_1001" | grep -q "ulaw"; then
    test_pass "Endpoint 1001 allows ulaw codec"
else
    test_warn "Endpoint 1001 may not have ulaw codec enabled"
fi

#============================================================================
# Test 6: AORs (Address of Record)
#============================================================================
echo ""
echo "Test 6: AORs Configuration"

AORS_OUTPUT=$(docker exec asterisk asterisk -rx "pjsip show aors" 2>/dev/null)

# Check AOR 1000
if echo "$AORS_OUTPUT" | grep -q "aor-1000"; then
    test_pass "AOR aor-1000 is configured"

    # Check if it has a contact
    AOR_1000_DETAIL=$(docker exec asterisk asterisk -rx "pjsip show aor aor-1000" 2>/dev/null)
    if echo "$AOR_1000_DETAIL" | grep -q "contact="; then
        CONTACT_1000=$(echo "$AOR_1000_DETAIL" | grep "contact=" | awk '{print $3}')
        test_pass "AOR aor-1000 has contact: $CONTACT_1000"

        # Warn if using default IP
        if echo "$CONTACT_1000" | grep -q "192.168.1.102"; then
            test_warn "AOR aor-1000 using example IP (192.168.1.102)"
            print_info "Update in pjsip.conf to match your actual SIP client IP"
        fi
    else
        test_warn "AOR aor-1000 may not have a contact configured"
    fi
else
    test_fail "AOR aor-1000 not found"
fi

# Check AOR 1001
if echo "$AORS_OUTPUT" | grep -q "aor-1001"; then
    test_pass "AOR aor-1001 is configured"

    AOR_1001_DETAIL=$(docker exec asterisk asterisk -rx "pjsip show aor aor-1001" 2>/dev/null)
    if echo "$AOR_1001_DETAIL" | grep -q "contact="; then
        CONTACT_1001=$(echo "$AOR_1001_DETAIL" | grep "contact=" | awk '{print $3}')
        test_pass "AOR aor-1001 has contact: $CONTACT_1001"

        if echo "$CONTACT_1001" | grep -q "192.168.1.101"; then
            test_warn "AOR aor-1001 using example IP (192.168.1.101)"
            print_info "Update in pjsip.conf to match your actual SIP client IP"
        fi
    else
        test_warn "AOR aor-1001 may not have a contact configured"
    fi
else
    test_fail "AOR aor-1001 not found"
fi

#============================================================================
# Test 7: Authentication Configuration
#============================================================================
echo ""
echo "Test 7: Authentication Configuration"

AUTHS_OUTPUT=$(docker exec asterisk asterisk -rx "pjsip show auths" 2>/dev/null)

if echo "$AUTHS_OUTPUT" | grep -q "auth-1000"; then
    test_pass "Auth object auth-1000 is configured"
else
    test_fail "Auth object auth-1000 not found"
fi

if echo "$AUTHS_OUTPUT" | grep -q "auth-1001"; then
    test_pass "Auth object auth-1001 is configured"
else
    test_fail "Auth object auth-1001 not found"
fi

#============================================================================
# Test 8: Codec Modules
#============================================================================
echo ""
echo "Test 8: Codec Modules"

CODEC_ULAW=$(docker exec asterisk asterisk -rx "module show like codec_ulaw.so" 2>/dev/null)
if echo "$CODEC_ULAW" | grep -q "codec_ulaw.so"; then
    test_pass "ulaw codec module is loaded"
else
    test_fail "ulaw codec module is not loaded"
fi

CODEC_ALAW=$(docker exec asterisk asterisk -rx "module show like codec_alaw.so" 2>/dev/null)
if echo "$CODEC_ALAW" | grep -q "codec_alaw.so"; then
    test_pass "alaw codec module is loaded"
else
    test_fail "alaw codec module is not loaded"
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
    echo -e "${GREEN}✓ All PJSIP configuration tests passed!${NC}"
    echo ""
    echo "Your PJSIP configuration is loaded correctly."
    echo ""
    echo "Next steps:"
    echo "  • Run dialplan verification: ./scripts/verify-dialplan.sh"
    echo "  • Configure SIP clients and make test calls"
    echo "  • View detailed endpoint info:"
    echo "    docker exec asterisk asterisk -rx 'pjsip show endpoint 1000'"
    echo ""
    exit 0
else
    echo -e "${RED}✗ Some PJSIP configuration tests failed${NC}"
    echo ""
    echo "Common fixes:"
    echo "  • Check configuration: cat asterisk/pjsip.conf"
    echo "  • Reload PJSIP: docker exec asterisk asterisk -rx 'module reload res_pjsip'"
    echo "  • Check for syntax errors in logs: docker compose logs"
    echo "  • Update IP addresses in pjsip.conf to match your SIP clients"
    echo ""
    exit 1
fi
