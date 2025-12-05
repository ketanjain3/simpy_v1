#!/bin/bash
#============================================================================
# Network Verification Script
#============================================================================
# Verifies Docker networking is configured correctly for Asterisk PJSIP
# Tests each layer: container status, IP assignment, port mappings, sockets
#============================================================================

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Test counters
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

print_header "Network Verification"

#============================================================================
# Test 1: Container Running
#============================================================================
echo ""
echo "Test 1: Container Status"
if docker ps | grep -q asterisk; then
    CONTAINER_STATUS=$(docker ps --format "{{.Status}}" --filter "name=asterisk")
    test_pass "Container is running ($CONTAINER_STATUS)"
else
    test_fail "Container is not running"
    echo ""
    echo "Start the container with: docker compose up -d"
    exit 1
fi

#============================================================================
# Test 2: Container IP Address
#============================================================================
echo ""
echo "Test 2: Container IP Address"
CONTAINER_IP=$(docker inspect asterisk 2>/dev/null | grep '"IPAddress"' | head -n1 | awk -F'"' '{print $4}')

if [ -n "$CONTAINER_IP" ] && [ "$CONTAINER_IP" != "null" ]; then
    if [[ $CONTAINER_IP =~ ^172\.17\. ]]; then
        test_pass "Container has valid IP: $CONTAINER_IP"
    else
        test_warn "Container IP is unusual: $CONTAINER_IP (expected 172.17.0.x)"
        print_info "This may be fine if you're using a custom Docker network"
    fi
else
    test_fail "Cannot determine container IP"
fi

#============================================================================
# Test 3: Port Mappings
#============================================================================
echo ""
echo "Test 3: Port Mappings"

# Check SIP port mapping
SIP_PORT=$(docker port asterisk 5060/udp 2>/dev/null)
if [ -n "$SIP_PORT" ]; then
    test_pass "SIP port 5060/udp is mapped: $SIP_PORT"
else
    test_fail "SIP port 5060/udp is not mapped"
fi

# Check RTP port range (sample a few ports)
RTP_PORTS_FOUND=0
for port in 10000 10100 15000 19999; do
    if docker port asterisk "$port/udp" &>/dev/null; then
        ((RTP_PORTS_FOUND++))
    fi
done

if [ $RTP_PORTS_FOUND -ge 3 ]; then
    test_pass "RTP port range 10000-20000/udp is mapped (sampled $RTP_PORTS_FOUND ports)"
else
    test_warn "RTP port range may not be fully mapped (only $RTP_PORTS_FOUND/4 sampled ports found)"
fi

#============================================================================
# Test 4: Socket Listening (inside container)
#============================================================================
echo ""
echo "Test 4: Socket Listening"

# Check if Asterisk is listening on port 5060
SOCKET_CHECK=$(docker exec asterisk netstat -ulnp 2>/dev/null | grep ":5060" || echo "")
if [ -n "$SOCKET_CHECK" ]; then
    test_pass "Asterisk is listening on port 5060"
    print_info "$SOCKET_CHECK"
else
    test_fail "Asterisk is not listening on port 5060"
    print_info "Check with: docker exec asterisk netstat -ulnp | grep asterisk"
fi

#============================================================================
# Test 5: iptables NAT Rules (requires sudo)
#============================================================================
echo ""
echo "Test 5: iptables NAT Rules"

if [ "$EUID" -eq 0 ] || sudo -n true 2>/dev/null; then
    NAT_RULES=$(sudo iptables -t nat -L DOCKER -n 2>/dev/null | grep "5060" || echo "")
    if [ -n "$NAT_RULES" ]; then
        test_pass "iptables DNAT rule found for port 5060"
        print_info "$(echo "$NAT_RULES" | head -n1)"
    else
        test_warn "No iptables NAT rule found for port 5060"
        print_info "This might be normal depending on your Docker setup"
    fi
else
    test_warn "Skipping iptables check (requires sudo)"
    print_info "Run with sudo to check iptables: sudo $0"
fi

#============================================================================
# Test 6: Network Connectivity
#============================================================================
echo ""
echo "Test 6: Network Connectivity"

# Check if we can reach the container
if docker exec asterisk ping -c 1 8.8.8.8 &>/dev/null; then
    test_pass "Container has internet connectivity"
else
    test_warn "Container cannot reach internet"
    print_info "This may be fine if you're in an isolated network"
fi

# Check if container can resolve DNS
if docker exec asterisk nslookup google.com &>/dev/null; then
    test_pass "Container can resolve DNS"
else
    test_warn "Container cannot resolve DNS"
fi

#============================================================================
# Test 7: Host Network Information
#============================================================================
echo ""
echo "Test 7: Host Network Information"

HOST_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
if [ -n "$HOST_IP" ]; then
    test_pass "Host IP detected: $HOST_IP"
    print_info "Configure SIP clients to connect to this IP"
else
    test_warn "Could not determine host IP automatically"
    print_info "Use 'ip addr' or 'ifconfig' to find your host IP"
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
    echo -e "${GREEN}✓ All network tests passed!${NC}"
    echo ""
    echo "Your network configuration is ready for SIP communication."
    echo ""
    echo "Next steps:"
    echo "  • Run PJSIP verification: ./scripts/verify-pjsip.sh"
    echo "  • Configure SIP clients to connect to: $HOST_IP:5060"
    echo ""
    exit 0
else
    echo -e "${RED}✗ Some network tests failed${NC}"
    echo ""
    echo "Common fixes:"
    echo "  • Ensure container is running: docker compose up -d"
    echo "  • Check Docker logs: docker compose logs"
    echo "  • Restart container: docker compose restart"
    echo "  • Rebuild if needed: docker compose build --no-cache"
    echo ""
    exit 1
fi
