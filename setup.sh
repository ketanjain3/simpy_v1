#!/bin/bash
#============================================================================
# Asterisk PJSIP Learning Project - Automated Setup Script
#============================================================================
# This script automates the building and starting of the Asterisk container.
# It performs validation checks and provides helpful feedback.
#============================================================================

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Helper functions
print_header() {
    echo ""
    echo -e "${BLUE}============================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}============================================${NC}"
    echo ""
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠ $1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ $1${NC}"
}

# Check if running as root
if [ "$EUID" -eq 0 ]; then
    print_error "Please do not run this script as root"
    exit 1
fi

print_header "Asterisk PJSIP Learning Project Setup"

#============================================================================
# Step 1: Check Prerequisites
#============================================================================
print_header "Step 1: Checking Prerequisites"

# Check Docker
if ! command -v docker &> /dev/null; then
    print_error "Docker is not installed"
    echo "Please install Docker: https://docs.docker.com/get-docker/"
    exit 1
fi
print_success "Docker is installed ($(docker --version))"

# Check Docker Compose
if ! docker compose version &> /dev/null; then
    print_error "Docker Compose is not installed"
    echo "Please install Docker Compose v2"
    exit 1
fi
print_success "Docker Compose is installed ($(docker compose version))"

# Check if Docker daemon is running
if ! docker ps &> /dev/null; then
    print_error "Docker daemon is not running"
    echo "Please start Docker daemon"
    exit 1
fi
print_success "Docker daemon is running"

# Check for tcpdump (optional but recommended)
if command -v tcpdump &> /dev/null; then
    print_success "tcpdump is available for packet capture"
else
    print_warning "tcpdump not found (optional, but recommended for learning)"
fi

#============================================================================
# Step 2: Check Configuration Files
#============================================================================
print_header "Step 2: Checking Configuration Files"

# Check if configuration files exist
CONFIG_FILES=(
    "asterisk/pjsip.conf"
    "asterisk/extensions.conf"
    "asterisk/modules.conf"
    "docker/entrypoint.sh"
)

for file in "${CONFIG_FILES[@]}"; do
    if [ ! -f "$file" ]; then
        print_error "Configuration file missing: $file"
        exit 1
    fi
    print_success "Found: $file"
done

# Check if IP addresses have been configured
if grep -q "192.168.1.102" asterisk/pjsip.conf && grep -q "192.168.1.101" asterisk/pjsip.conf; then
    print_warning "Default IP addresses detected in pjsip.conf"
    echo ""
    echo "You need to configure the IP addresses for your SIP clients."
    echo "Edit asterisk/pjsip.conf and update these lines:"
    echo ""
    echo "  [aor-1000]"
    echo "  contact=sip:1000@YOUR_DEVICE_IP:5060"
    echo ""
    echo "  [aor-1001]"
    echo "  contact=sip:1001@YOUR_DEVICE_IP:5060"
    echo ""
    read -p "Have you configured the IP addresses? (y/N) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_error "Please configure IP addresses before continuing"
        exit 1
    fi
fi

print_success "Configuration files validated"

#============================================================================
# Step 3: Build Docker Image
#============================================================================
print_header "Step 3: Building Docker Image"

print_info "This will take 5-10 minutes on first build..."
echo ""

if docker compose build; then
    print_success "Docker image built successfully"
else
    print_error "Failed to build Docker image"
    exit 1
fi

#============================================================================
# Step 4: Start Container
#============================================================================
print_header "Step 4: Starting Container"

# Stop existing container if running
if docker ps -a | grep -q asterisk; then
    print_info "Stopping existing container..."
    docker compose down
fi

# Start container
if docker compose up -d; then
    print_success "Container started successfully"
else
    print_error "Failed to start container"
    exit 1
fi

# Wait for Asterisk to be ready
print_info "Waiting for Asterisk to initialize..."
sleep 5

# Check if container is running
if docker ps | grep -q asterisk; then
    print_success "Container is running"
else
    print_error "Container failed to start"
    echo ""
    echo "Check logs with: docker compose logs"
    exit 1
fi

#============================================================================
# Step 5: Verify Installation
#============================================================================
print_header "Step 5: Verifying Installation"

# Check Asterisk version
ASTERISK_VERSION=$(docker exec asterisk asterisk -rx "core show version" 2>/dev/null | head -n1 || echo "")
if [ -n "$ASTERISK_VERSION" ]; then
    print_success "Asterisk is responding"
    echo "   $ASTERISK_VERSION"
else
    print_error "Cannot connect to Asterisk"
    exit 1
fi

# Check PJSIP transport
TRANSPORT_CHECK=$(docker exec asterisk asterisk -rx "pjsip show transports" 2>/dev/null | grep -c "transport-udp" || echo "0")
if [ "$TRANSPORT_CHECK" -gt 0 ]; then
    print_success "PJSIP transport is loaded"
else
    print_warning "PJSIP transport not found"
fi

# Check endpoints
ENDPOINT_COUNT=$(docker exec asterisk asterisk -rx "pjsip show endpoints" 2>/dev/null | grep -c "Endpoint:" || echo "0")
if [ "$ENDPOINT_COUNT" -ge 2 ]; then
    print_success "Endpoints configured ($ENDPOINT_COUNT found)"
else
    print_warning "Expected 2 endpoints, found $ENDPOINT_COUNT"
fi

# Check dialplan
DIALPLAN_CHECK=$(docker exec asterisk asterisk -rx "dialplan show from-internal" 2>/dev/null | grep -c "_XXXX" || echo "0")
if [ "$DIALPLAN_CHECK" -gt 0 ]; then
    print_success "Dialplan is loaded"
else
    print_warning "Dialplan not found"
fi

#============================================================================
# Step 6: Display Network Information
#============================================================================
print_header "Step 6: Network Information"

# Get container IP
CONTAINER_IP=$(docker inspect asterisk | grep '"IPAddress"' | head -n1 | awk -F'"' '{print $4}')
print_info "Container IP: $CONTAINER_IP"

# Get host IP (best guess)
HOST_IP=$(hostname -I | awk '{print $1}')
print_info "Host IP (likely): $HOST_IP"

# Show port mappings
print_info "Port Mappings:"
docker port asterisk | while read line; do
    echo "   $line"
done

#============================================================================
# Setup Complete!
#============================================================================
print_header "Setup Complete! 🎉"

echo "Your Asterisk PJSIP learning environment is ready!"
echo ""
echo -e "${GREEN}Next Steps:${NC}"
echo ""
echo "1. Configure your SIP clients with these settings:"
echo "   • Server: $HOST_IP"
echo "   • Port: 5060"
echo "   • Transport: UDP"
echo ""
echo "   Extension 1000:"
echo "   • Username: 1000"
echo "   • Password: secure1000pass"
echo ""
echo "   Extension 1001:"
echo "   • Username: 1001"
echo "   • Password: secure1001pass"
echo ""
echo "2. Access the Asterisk CLI:"
echo "   docker exec -it asterisk asterisk -rvvvvv"
echo ""
echo "3. Make a test call:"
echo "   From extension 1001, dial: 1000"
echo ""
echo "4. Capture packets (in another terminal):"
echo "   sudo tcpdump -i any -n 'port 5060 or portrange 10000-20000' -w /tmp/call.pcap"
echo ""
echo "5. View logs:"
echo "   docker compose logs -f"
echo ""
echo -e "${BLUE}Useful Commands:${NC}"
echo "   • Show endpoints:  docker exec asterisk asterisk -rx \"pjsip show endpoints\""
echo "   • Show channels:   docker exec asterisk asterisk -rx \"core show channels\""
echo "   • Show dialplan:   docker exec asterisk asterisk -rx \"dialplan show from-internal\""
echo "   • Restart:         docker compose restart"
echo "   • Stop:            docker compose down"
echo ""
echo -e "${BLUE}Documentation:${NC}"
echo "   • Setup Guide:     SETUP.md"
echo "   • Deep Dive:       README.md"
echo "   • Dev Guide:       CLAUDE.md"
echo ""
echo "Happy Learning! 📚"
echo ""
