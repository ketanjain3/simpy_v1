#!/bin/bash
#============================================================================
# Comprehensive Diagnostic Script
#============================================================================
# Follows the 5-layer troubleshooting methodology:
# Layer 1: Network (host packet capture)
# Layer 2: Docker (container packet arrival)
# Layer 3: Endpoint (PJSIP recognition)
# Layer 4: Dialplan (call routing execution)
# Layer 5: Media (RTP statistics)
#============================================================================

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

LAYER_FAILED=0

print_header() {
    echo ""
    echo -e "${CYAN}============================================${NC}"
    echo -e "${CYAN}$1${NC}"
    echo -e "${CYAN}============================================${NC}"
}

layer_pass() {
    echo -e "${GREEN}✓ LAYER $1 PASS${NC}: $2"
}

layer_fail() {
    echo -e "${RED}✗ LAYER $1 FAIL${NC}: $2"
    LAYER_FAILED=$1
}

layer_warn() {
    echo -e "${YELLOW}⚠ LAYER $1 WARN${NC}: $2"
}

print_info() {
    echo -e "${BLUE}  ℹ ${NC}$1"
}

print_command() {
    echo -e "${YELLOW}  \$ ${NC}$1"
}

print_header "Asterisk PJSIP Diagnostic Tool"
echo "This script checks all layers systematically"
echo ""

# Parse command line arguments
CLIENT_IP=""
if [ $# -eq 1 ]; then
    CLIENT_IP=$1
    echo "Testing connectivity with SIP client: $CLIENT_IP"
fi

#============================================================================
# LAYER 1: Network - Host Level
#============================================================================
print_header "LAYER 1: Network (Host)"

echo "Test 1.1: Docker Host Status"
if docker ps &>/dev/null; then
    layer_pass 1 "Docker daemon is running"
else
    layer_fail 1 "Docker daemon is not running"
    echo ""
    echo "Fix: Start Docker daemon"
    exit 1
fi

echo ""
echo "Test 1.2: Network Interface Check"
INTERFACES=$(ip link show | grep "state UP" | wc -l)
if [ "$INTERFACES" -gt 0 ]; then
    layer_pass 1 "Network interfaces are up ($INTERFACES active)"
    print_info "Active interfaces:"
    ip link show | grep "state UP" | awk -F': ' '{print "    " $2}' | sed 's/@.*//'
else
    layer_warn 1 "No active network interfaces found"
fi

echo ""
echo "Test 1.3: Host Firewall (iptables)"
if [ "$EUID" -eq 0 ] || sudo -n true 2>/dev/null; then
    FORWARD_POLICY=$(sudo iptables -L FORWARD -n | grep "^Chain FORWARD" | awk '{print $4}')
    if [ "$FORWARD_POLICY" != "DROP" ]; then
        layer_pass 1 "Firewall FORWARD policy allows Docker traffic"
    else
        layer_warn 1 "Firewall FORWARD policy is DROP (may block traffic)"
    fi
else
    print_info "Run with sudo to check firewall rules"
fi

if [ -n "$CLIENT_IP" ]; then
    echo ""
    echo "Test 1.4: Client Reachability"
    if ping -c 1 -W 2 "$CLIENT_IP" &>/dev/null; then
        layer_pass 1 "SIP client $CLIENT_IP is reachable via ping"
    else
        layer_warn 1 "Cannot ping SIP client $CLIENT_IP"
        print_info "Client may have ICMP disabled (this is often normal)"
    fi
fi

#============================================================================
# LAYER 2: Docker - Container Level
#============================================================================
print_header "LAYER 2: Docker (Container)"

echo "Test 2.1: Container Status"
if docker ps | grep -q asterisk; then
    layer_pass 2 "Asterisk container is running"

    CONTAINER_STATUS=$(docker inspect asterisk --format='{{.State.Status}}')
    CONTAINER_HEALTH=$(docker inspect asterisk --format='{{.State.Health.Status}}' 2>/dev/null || echo "no-healthcheck")

    print_info "Status: $CONTAINER_STATUS"
    if [ "$CONTAINER_HEALTH" != "no-healthcheck" ]; then
        print_info "Health: $CONTAINER_HEALTH"
    fi
else
    layer_fail 2 "Asterisk container is not running"
    echo ""
    echo "Fix: docker compose up -d"
    exit 1
fi

echo ""
echo "Test 2.2: Container Network"
CONTAINER_IP=$(docker inspect asterisk --format='{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}')
if [ -n "$CONTAINER_IP" ]; then
    layer_pass 2 "Container has IP address: $CONTAINER_IP"
else
    layer_fail 2 "Container does not have an IP address"
fi

echo ""
echo "Test 2.3: Port Mappings"
SIP_PORT=$(docker port asterisk 5060/udp 2>/dev/null)
if [ -n "$SIP_PORT" ]; then
    layer_pass 2 "SIP port 5060/udp is mapped: $SIP_PORT"
else
    layer_fail 2 "SIP port 5060/udp is not mapped"
fi

RTP_PORT=$(docker port asterisk 10000/udp 2>/dev/null)
if [ -n "$RTP_PORT" ]; then
    layer_pass 2 "RTP ports are mapped (sample: 10000/udp → $RTP_PORT)"
else
    layer_warn 2 "RTP port mapping not verified"
fi

echo ""
echo "Test 2.4: Container Logs (recent errors)"
ERROR_COUNT=$(docker logs asterisk 2>&1 | tail -n 50 | grep -ci "error" || echo "0")
if [ "$ERROR_COUNT" -eq 0 ]; then
    layer_pass 2 "No recent errors in container logs"
else
    layer_warn 2 "Found $ERROR_COUNT error messages in recent logs"
    print_info "Check logs: docker compose logs --tail=50"
fi

#============================================================================
# LAYER 3: Endpoint - PJSIP Configuration
#============================================================================
print_header "LAYER 3: Endpoint (PJSIP)"

echo "Test 3.1: PJSIP Module Status"
if docker exec asterisk asterisk -rx "module show like res_pjsip.so" 2>/dev/null | grep -q "res_pjsip.so"; then
    layer_pass 3 "PJSIP module is loaded"
else
    layer_fail 3 "PJSIP module is not loaded"
    echo ""
    echo "Fix: docker exec asterisk asterisk -rx 'module load res_pjsip.so'"
    exit 1
fi

echo ""
echo "Test 3.2: Transport Status"
TRANSPORT_STATUS=$(docker exec asterisk asterisk -rx "pjsip show transports" 2>/dev/null | grep "transport-udp")
if [ -n "$TRANSPORT_STATUS" ]; then
    layer_pass 3 "Transport 'transport-udp' is active"
    print_info "$TRANSPORT_STATUS"
else
    layer_fail 3 "Transport is not configured"
fi

echo ""
echo "Test 3.3: Socket Binding"
SOCKET_BIND=$(docker exec asterisk netstat -ulnp 2>/dev/null | grep ":5060")
if [ -n "$SOCKET_BIND" ]; then
    layer_pass 3 "Asterisk is listening on port 5060"
    print_info "$(echo "$SOCKET_BIND" | awk '{print $4}')"
else
    layer_fail 3 "Asterisk is not listening on port 5060"
fi

echo ""
echo "Test 3.4: Endpoint Configuration"
ENDPOINT_COUNT=$(docker exec asterisk asterisk -rx "pjsip show endpoints" 2>/dev/null | grep -c "Endpoint:" || echo "0")
if [ "$ENDPOINT_COUNT" -ge 2 ]; then
    layer_pass 3 "Found $ENDPOINT_COUNT endpoints configured"

    # List endpoints
    print_info "Configured endpoints:"
    docker exec asterisk asterisk -rx "pjsip show endpoints" 2>/dev/null | grep "Endpoint:" | while read line; do
        print_info "  $line"
    done
else
    layer_fail 3 "Expected at least 2 endpoints, found $ENDPOINT_COUNT"
fi

echo ""
echo "Test 3.5: AOR Contacts"
AOR_1000=$(docker exec asterisk asterisk -rx "pjsip show aor aor-1000" 2>/dev/null | grep "contact=")
if [ -n "$AOR_1000" ]; then
    layer_pass 3 "Endpoint 1000 has contact configured"
    CONTACT_IP=$(echo "$AOR_1000" | grep -oP 'sip:\d+@\K[^:]+')
    print_info "  Contact IP: $CONTACT_IP"

    if [ "$CONTACT_IP" = "192.168.1.102" ]; then
        layer_warn 3 "Using example IP for endpoint 1000"
        print_info "Update in asterisk/pjsip.conf if this is not your client IP"
    fi
else
    layer_fail 3 "Endpoint 1000 does not have contact configured"
fi

#============================================================================
# LAYER 4: Dialplan - Call Routing
#============================================================================
print_header "LAYER 4: Dialplan (Routing)"

echo "Test 4.1: Dialplan Module"
if docker exec asterisk asterisk -rx "module show like pbx_config.so" 2>/dev/null | grep -q "pbx_config.so"; then
    layer_pass 4 "Dialplan module is loaded"
else
    layer_fail 4 "Dialplan module is not loaded"
fi

echo ""
echo "Test 4.2: Context Existence"
if docker exec asterisk asterisk -rx "dialplan show from-internal" 2>/dev/null | grep -q "_XXXX"; then
    layer_pass 4 "Context 'from-internal' is configured"
else
    layer_fail 4 "Context 'from-internal' not found or empty"
fi

echo ""
echo "Test 4.3: Extension Pattern"
PATTERN_CHECK=$(docker exec asterisk asterisk -rx "dialplan show from-internal" 2>/dev/null | grep "_XXXX")
if [ -n "$PATTERN_CHECK" ]; then
    layer_pass 4 "Pattern '_XXXX' is defined"

    # Count priorities
    PRIORITY_COUNT=$(echo "$PATTERN_CHECK" | wc -l)
    print_info "  Found $PRIORITY_COUNT priorities"
else
    layer_fail 4 "Pattern '_XXXX' not found"
fi

echo ""
echo "Test 4.4: Extension Matching"
EXT_MATCH=$(docker exec asterisk asterisk -rx "dialplan show 1000@from-internal" 2>/dev/null)
if echo "$EXT_MATCH" | grep -q "_XXXX"; then
    layer_pass 4 "Extension 1000 matches dialplan pattern"
else
    layer_fail 4 "Extension 1000 does not match any pattern"
fi

echo ""
echo "Test 4.5: Required Applications"
APPS_MISSING=0

if docker exec asterisk asterisk -rx "core show applications" 2>/dev/null | grep -q "^  Dial "; then
    layer_pass 4 "Dial application is available"
else
    layer_fail 4 "Dial application not found"
    ((APPS_MISSING++))
fi

if [ $APPS_MISSING -gt 0 ]; then
    print_info "Missing $APPS_MISSING required applications"
fi

#============================================================================
# LAYER 5: Media - RTP Statistics
#============================================================================
print_header "LAYER 5: Media (RTP)"

echo "Test 5.1: RTP Engine Module"
if docker exec asterisk asterisk -rx "module show like res_rtp_asterisk.so" 2>/dev/null | grep -q "res_rtp_asterisk.so"; then
    layer_pass 5 "RTP engine module is loaded"
else
    layer_fail 5 "RTP engine module is not loaded"
fi

echo ""
echo "Test 5.2: Codec Modules"
CODEC_ULAW=$(docker exec asterisk asterisk -rx "module show like codec_ulaw.so" 2>/dev/null | grep -c "codec_ulaw.so" || echo "0")
CODEC_ALAW=$(docker exec asterisk asterisk -rx "module show like codec_alaw.so" 2>/dev/null | grep -c "codec_alaw.so" || echo "0")

if [ "$CODEC_ULAW" -gt 0 ] && [ "$CODEC_ALAW" -gt 0 ]; then
    layer_pass 5 "Required codecs are loaded (ulaw, alaw)"
else
    layer_warn 5 "Some codecs may not be loaded"
    print_info "ulaw: $CODEC_ULAW, alaw: $CODEC_ALAW"
fi

echo ""
echo "Test 5.3: Active Channels"
ACTIVE_CHANNELS=$(docker exec asterisk asterisk -rx "core show channels" 2>/dev/null | grep "active channel" | awk '{print $1}')
if [ -n "$ACTIVE_CHANNELS" ]; then
    if [ "$ACTIVE_CHANNELS" -eq 0 ]; then
        layer_pass 5 "No active calls (system idle)"
        print_info "Make a test call to see RTP statistics"
    else
        layer_pass 5 "Found $ACTIVE_CHANNELS active channel(s)"
        print_info "View RTP stats: docker exec asterisk asterisk -rx 'rtp show stats'"
    fi
else
    layer_warn 5 "Cannot determine active channel count"
fi

#============================================================================
# Summary and Recommendations
#============================================================================
print_header "Diagnostic Summary"

echo ""
if [ $LAYER_FAILED -eq 0 ]; then
    echo -e "${GREEN}✓ ALL LAYERS PASSED${NC}"
    echo ""
    echo "Your Asterisk PJSIP system is fully operational!"
    echo ""
    echo "Ready for testing:"
    echo "  1. Configure SIP clients (see SETUP.md)"
    echo "  2. Make test calls between extensions"
    echo "  3. Monitor in real-time:"
    print_command "docker exec -it asterisk asterisk -rvvvvv"
    echo "  4. Capture packets:"
    print_command "sudo tcpdump -i any -n 'port 5060 or portrange 10000-20000' -w /tmp/call.pcap"
    echo ""
else
    echo -e "${RED}✗ FAILED AT LAYER $LAYER_FAILED${NC}"
    echo ""

    case $LAYER_FAILED in
        1)
            echo "Layer 1 (Network) issues detected:"
            echo "  • Check Docker daemon: systemctl status docker"
            echo "  • Check network interfaces: ip link show"
            echo "  • Check firewall: sudo iptables -L -n"
            ;;
        2)
            echo "Layer 2 (Docker) issues detected:"
            echo "  • Start container: docker compose up -d"
            echo "  • Check logs: docker compose logs"
            echo "  • Rebuild: docker compose build --no-cache"
            echo "  • Check port conflicts: sudo netstat -ulnp | grep 5060"
            ;;
        3)
            echo "Layer 3 (PJSIP) issues detected:"
            echo "  • Check config: cat asterisk/pjsip.conf"
            echo "  • Reload PJSIP: docker exec asterisk asterisk -rx 'module reload res_pjsip'"
            echo "  • Update IP addresses in pjsip.conf"
            echo "  • Verify endpoints: docker exec asterisk asterisk -rx 'pjsip show endpoints'"
            ;;
        4)
            echo "Layer 4 (Dialplan) issues detected:"
            echo "  • Check config: cat asterisk/extensions.conf"
            echo "  • Reload dialplan: docker exec asterisk asterisk -rx 'dialplan reload'"
            echo "  • Verify syntax (no priority gaps)"
            echo "  • Show dialplan: docker exec asterisk asterisk -rx 'dialplan show from-internal'"
            ;;
        5)
            echo "Layer 5 (Media/RTP) issues detected:"
            echo "  • Check codec modules: docker exec asterisk asterisk -rx 'module show like codec'"
            echo "  • Verify RTP ports: docker port asterisk"
            echo "  • Check firewall allows UDP 10000-20000"
            echo "  • During call, check: docker exec asterisk asterisk -rx 'rtp show stats'"
            ;;
    esac
    echo ""
fi

echo "Run individual verification scripts:"
echo "  • Network:  ./scripts/verify-network.sh"
echo "  • PJSIP:    ./scripts/verify-pjsip.sh"
echo "  • Dialplan: ./scripts/verify-dialplan.sh"
echo ""

exit $LAYER_FAILED
