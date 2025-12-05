# Asterisk PJSIP Learning Project - Setup Guide

This guide will walk you through building and running your Asterisk PJSIP learning environment from scratch.

## Prerequisites

### Required Software
- **Docker** (version 20.10 or higher)
- **Docker Compose** (version 2.0 or higher)
- **Basic tools**: `tcpdump`, `netstat` or `ss` (for network debugging)

### Check Prerequisites
```bash
# Check Docker
docker --version
docker compose version

# Check if Docker daemon is running
docker ps

# Check tcpdump
which tcpdump
```

### Network Access
- You'll need at least one device on your network to act as a SIP client
- Recommended: Two devices (one for extension 1000, one for extension 1001)
- SIP softphone options:
  - **Zoiper** (Windows, Mac, Linux, iOS, Android)
  - **Linphone** (Windows, Mac, Linux, iOS, Android)
  - **MicroSIP** (Windows)
  - **Bria** (Windows, Mac, iOS, Android)

## Step 1: Configure IP Addresses

**IMPORTANT**: Before building, you must configure the IP addresses of your SIP clients.

1. Find your device IP addresses:
   ```bash
   # On Linux/Mac
   ip addr show
   # or
   ifconfig

   # On Windows
   ipconfig
   ```

2. Edit `asterisk/pjsip.conf` and update the contact addresses:
   ```ini
   [aor-1000]
   contact=sip:1000@YOUR_DEVICE_IP:5060    # Change this!

   [aor-1001]
   contact=sip:1001@YOUR_DEVICE_IP:5060    # Change this!
   ```

   **Example**:
   ```ini
   [aor-1000]
   contact=sip:1000@192.168.1.105:5060

   [aor-1001]
   contact=sip:1001@192.168.1.106:5060
   ```

## Step 2: Build the Docker Image

Build the Asterisk container image:

```bash
# Build the image (this will take 5-10 minutes)
docker compose build

# Verify the image was created
docker images | grep asterisk
```

**What's happening**:
- Downloads Debian base image
- Installs build dependencies
- Downloads and compiles Asterisk from source
- Enables PJSIP modules
- Creates asterisk user/group
- Sets up directory structure

## Step 3: Start Asterisk Container

Start the container in detached mode:

```bash
# Start the container
docker compose up -d

# Verify it's running
docker compose ps

# Check logs
docker compose logs -f
```

**Expected output**:
```
asterisk  | ==========================================
asterisk  | Starting Asterisk PJSIP Learning Container
asterisk  | ==========================================
asterisk  | Validating configuration files...
asterisk  | Configuration files validated successfully.
asterisk  |
asterisk  | Starting Asterisk with verbosity level: 3
```

## Step 4: Verify Network Layer

Check that Docker networking is configured correctly:

```bash
# 1. Verify container is running
docker ps | grep asterisk

# 2. Get container IP address (should be 172.17.0.x)
docker inspect asterisk | grep IPAddress

# 3. Check port mappings
docker port asterisk
# Expected:
# 5060/udp -> 0.0.0.0:5060
# 10000/udp -> 0.0.0.0:10000
# ... (through 20000)

# 4. Check socket is listening inside container
docker exec asterisk netstat -ulnp | grep 5060
# Expected: 0.0.0.0:5060 with asterisk process

# 5. Verify iptables NAT rules (requires sudo)
sudo iptables -t nat -L DOCKER -n | grep 5060
# Expected: DNAT rule for port 5060
```

## Step 5: Verify Asterisk Configuration

Connect to Asterisk CLI and verify configuration:

```bash
# Connect to Asterisk CLI (very verbose)
docker exec -it asterisk asterisk -rvvvvv
```

Inside the CLI, run these verification commands:

```
# Check Asterisk version
core show version

# Verify PJSIP transport is loaded
pjsip show transports
# Expected: transport-udp on 0.0.0.0:5060

# Verify endpoints are configured
pjsip show endpoints
# Expected: 1000 and 1001 listed

# Check specific endpoint details
pjsip show endpoint 1000
pjsip show endpoint 1001

# Verify AORs have contacts
pjsip show aors
# Expected: aor-1000 and aor-1001 with contact addresses

# Verify authentication objects
pjsip show auths

# Check dialplan
dialplan show from-internal
# Expected: _XXXX pattern with Answer, Dial, Hangup

# Check loaded modules
module show like pjsip
module show like codec

# Exit CLI
exit
```

## Step 6: Configure SIP Clients

Configure your SIP softphones with these settings:

### Extension 1000
- **Account Name**: Extension 1000
- **Username**: 1000
- **Password**: secure1000pass
- **Domain/Server**: `YOUR_HOST_IP` (the machine running Docker)
- **Port**: 5060
- **Transport**: UDP
- **Proxy/Outbound Proxy**: (leave empty)
- **Codec**: Allow ulaw and/or alaw

### Extension 1001
- **Account Name**: Extension 1001
- **Username**: 1001
- **Password**: secure1001pass
- **Domain/Server**: `YOUR_HOST_IP` (the machine running Docker)
- **Port**: 5060
- **Transport**: UDP
- **Proxy/Outbound Proxy**: (leave empty)
- **Codec**: Allow ulaw and/or alaw

**Find your host IP**:
```bash
# Linux/Mac
hostname -I | awk '{print $1}'

# Or check your network interface
ip addr show | grep "inet "
```

**Example Configuration**:
If your Docker host is at 192.168.1.100:
- Server: `192.168.1.100`
- Port: `5060`

## Step 7: Test Your First Call

### Prepare for Testing

1. **Start packet capture** (in a new terminal):
   ```bash
   sudo tcpdump -i any -n 'port 5060 or portrange 10000-20000' -w /tmp/call.pcap
   ```

2. **Watch Asterisk CLI** (in another terminal):
   ```bash
   docker exec -it asterisk asterisk -rvvvvv
   ```

### Make a Test Call

1. From SIP client 1001, dial: `1000`
2. Answer the call on SIP client 1000
3. Speak into the microphone and verify audio works both ways
4. Hang up

### Observe the Call Flow

In the Asterisk CLI, you should see:

```
-- PJSIP/1001-00000001 is calling 1000
-- Called PJSIP/1000
-- PJSIP/1000-00000002 is ringing
-- PJSIP/1000-00000002 answered
-- Channel PJSIP/1001-00000001 joined bridge
-- Channel PJSIP/1000-00000002 joined bridge
-- Channel PJSIP/1000-00000002 left bridge
-- Channel PJSIP/1001-00000001 left bridge
```

### Analyze Packet Capture

Stop tcpdump (Ctrl+C) and analyze with Wireshark:

```bash
# Open in Wireshark
wireshark /tmp/call.pcap

# Or view SIP messages only with tcpdump
sudo tcpdump -r /tmp/call.pcap -n -A 'port 5060'
```

**What to look for**:
1. **SIP INVITE** from 1001 → Asterisk (initiates call)
2. **SIP 100 Trying** from Asterisk → 1001 (processing)
3. **SIP INVITE** from Asterisk → 1000 (ring the callee)
4. **SIP 180 Ringing** from 1000 → Asterisk (phone ringing)
5. **SIP 200 OK** from 1000 → Asterisk (call answered)
6. **SIP ACK** messages (confirm receipt)
7. **RTP packets** on ports 10000-20000 (voice data)
8. **SIP BYE** when call ends (hangup)

## Common Issues and Solutions

### Issue: Container won't start
```bash
# Check logs for errors
docker compose logs

# Common causes:
# - Configuration file syntax errors
# - Permission issues with volumes
```

### Issue: Endpoints not showing in CLI
```bash
# Check PJSIP configuration
docker exec asterisk asterisk -rx "pjsip show endpoints"

# Reload PJSIP module
docker exec asterisk asterisk -rx "module reload res_pjsip"

# Check for syntax errors in pjsip.conf
docker exec asterisk cat /etc/asterisk/pjsip.conf
```

### Issue: SIP client can't register
**Note**: This setup uses **static contacts**, not dynamic registration. Your SIP client doesn't need to "register" - it should just be able to make calls directly.

If you see registration errors, that's normal. The client should still be able to make calls.

### Issue: No audio during call
```bash
# Check RTP statistics during a call
docker exec asterisk asterisk -rx "rtp show stats"

# Verify codec negotiation
docker exec asterisk asterisk -rx "pjsip show endpoint 1000"
# Look for "allow" codecs - must have at least one in common

# Check firewall rules
sudo iptables -L -n | grep 10000
```

### Issue: Can't reach SIP clients
1. Verify IP addresses in `asterisk/pjsip.conf` match your actual devices
2. Check that devices are on the same network as Docker host
3. Disable firewalls temporarily for testing
4. Ensure SIP clients are actually running and listening on port 5060

## Useful Commands Reference

### Docker Operations
```bash
# Start container
docker compose up -d

# Stop container
docker compose down

# Restart container
docker compose restart

# View logs
docker compose logs -f

# Rebuild after changes
docker compose build --no-cache
```

### Asterisk CLI Access
```bash
# Connect to CLI (high verbosity)
docker exec -it asterisk asterisk -rvvvvv

# Execute single command remotely
docker exec asterisk asterisk -rx "COMMAND"

# Example commands:
docker exec asterisk asterisk -rx "pjsip show endpoints"
docker exec asterisk asterisk -rx "core show channels"
docker exec asterisk asterisk -rx "dialplan show from-internal"
```

### Configuration Reloading
```bash
# Reload dialplan (no downtime)
docker exec asterisk asterisk -rx "dialplan reload"

# Reload PJSIP configuration (no downtime)
docker exec asterisk asterisk -rx "module reload res_pjsip"

# Full restart (drops all calls)
docker compose restart
```

### Network Debugging
```bash
# Capture SIP messages only
sudo tcpdump -i any -n -A 'port 5060'

# Capture SIP + RTP to file
sudo tcpdump -i any -n 'port 5060 or portrange 10000-20000' -w /tmp/call.pcap

# View listening sockets
docker exec asterisk netstat -ulnp | grep asterisk
docker exec asterisk ss -ulnp | grep asterisk
```

## Next Steps

Now that your Asterisk PJSIP learning environment is running:

1. **Read the README.md** - Comprehensive deep dive into every component
2. **Make test calls** - Experiment with different scenarios
3. **Analyze packets** - Use Wireshark to understand SIP/RTP protocols
4. **Modify configurations** - Try the experiments in README Section 9:
   - Change SIP port
   - Modify codec negotiation
   - Test dialplan priority gaps
   - Add new endpoints

5. **Study the architecture** - Trace calls through all 5 layers:
   - Layer 1: Network (tcpdump)
   - Layer 2: Docker (iptables, container networking)
   - Layer 3: Asterisk endpoints (PJSIP configuration)
   - Layer 4: Dialplan (call routing logic)
   - Layer 5: Media (RTP statistics)

## Troubleshooting Methodology

When something doesn't work, check each layer systematically:

**Layer 1 - Network**: Is packet arriving at host?
```bash
sudo tcpdump -i any -n 'port 5060 and host CLIENT_IP'
```

**Layer 2 - Docker**: Is packet reaching container?
```bash
docker exec asterisk tcpdump -i eth0 -n port 5060
```

**Layer 3 - Endpoint**: Is endpoint recognized?
```bash
docker exec asterisk asterisk -rx "pjsip show endpoints"
```

**Layer 4 - Dialplan**: Is dialplan executing?
```bash
docker exec asterisk asterisk -rx "dialplan show from-internal"
```

**Layer 5 - Media**: Is RTP flowing?
```bash
docker exec asterisk asterisk -rx "rtp show stats"
```

## Learning Resources

- **README.md**: Complete technical deep dive
- **CLAUDE.md**: Development guidance and common commands
- **Asterisk Documentation**: https://docs.asterisk.org/
- **PJSIP Configuration**: https://wiki.asterisk.org/wiki/display/AST/Configuring+res_pjsip
- **SIP RFC 3261**: https://tools.ietf.org/html/rfc3261

## Getting Help

If you encounter issues:

1. Check the container logs: `docker compose logs`
2. Connect to Asterisk CLI: `docker exec -it asterisk asterisk -rvvvvv`
3. Verify configuration syntax
4. Test each layer systematically
5. Capture packets with tcpdump for analysis

Remember: The goal is learning, not just getting it working. Take time to understand what each component does and verify with commands!
