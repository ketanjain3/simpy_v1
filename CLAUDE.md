# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is an Asterisk PJSIP learning project focused on understanding telephony infrastructure from first principles. The goal is to build deep understanding of SIP (Session Initiation Protocol), RTP (Real-time Transport Protocol), and Asterisk internals - not just configuration.

**Key Philosophy**: No black boxes. Every concept is verifiable with commands and traceable through network packets, SIP messages, and Asterisk's internal processing.

## What This Project Builds

A SIP User Agent Server (UAS) running in Docker that:
- Listens for SIP messages on UDP port 5060
- Parses incoming INVITE requests to establish calls
- Routes voice packets (RTP streams over UDP) between endpoints
- Manages call state (ringing, answered, hungup)
- Uses Asterisk with PJSIP channel driver

## Technology Stack

- **Docker**: Linux container runtime for process isolation
- **Asterisk**: C application (daemon) with event loop for SIP processing
- **chan_pjsip.so**: Asterisk module implementing SIP channel driver
- **PJSIP library**: C++ SIP stack (libpjproject) for parsing and transactions
- **SIP Protocol**: Text-based protocol over UDP for call signaling
- **RTP Protocol**: Binary protocol over UDP for voice packets
- **Codecs**: ulaw/alaw audio compression

## Common Commands

### Docker Operations
```bash
# Start Asterisk container
docker run -d --name asterisk -p 5060:5060/udp -p 10000-20000:10000-20000/udp asterisk-image

# Restart Asterisk (drops all calls)
docker restart asterisk

# Stop container
docker stop asterisk

# View container IP
docker inspect asterisk | grep IPAddress

# View port mappings
docker port asterisk
```

### Asterisk CLI
```bash
# Connect to Asterisk CLI (very verbose)
docker exec -it asterisk asterisk -rvvvvv

# Execute single command remotely
docker exec asterisk asterisk -rx "COMMAND"

# Inside CLI - show endpoints
pjsip show endpoints

# Show active calls
core show channels

# Show RTP statistics
rtp show stats

# Show dialplan
dialplan show from-internal

# Reload dialplan (no downtime)
dialplan reload

# Reload PJSIP configuration (no downtime)
module reload res_pjsip

# Set verbosity level
core set verbose 5
```

### Network Debugging
```bash
# Capture SIP messages (text-based)
sudo tcpdump -i any -n -A 'port 5060'

# Capture SIP + RTP to file for Wireshark
sudo tcpdump -i any -n 'port 5060 or portrange 10000-20000' -w /tmp/call.pcap

# View Asterisk's listening sockets
docker exec asterisk netstat -ulnp | grep asterisk
docker exec asterisk ss -ulnp | grep asterisk

# View iptables NAT rules Docker created
sudo iptables -t nat -L DOCKER -n

# Capture inside container
docker exec asterisk tcpdump -i eth0 -n port 5060
```

## Configuration Architecture

### File Locations (inside container)
```
/etc/asterisk/pjsip.conf        # SIP endpoints, transports, auth, AORs
/etc/asterisk/extensions.conf   # Dialplan (call routing logic)
/etc/asterisk/modules.conf      # Module loading configuration
/var/log/asterisk/messages      # Asterisk logs
/usr/lib/asterisk/modules/      # Loadable modules (.so files)
```

### pjsip.conf Structure

Configuration uses object types that reference each other:

1. **transport** - UDP/TCP socket binding (foundational)
2. **endpoint** - Represents a SIP user/device
3. **aor** (Address of Record) - Contact information storage
4. **auth** - Authentication credentials
5. **identify** - IP-based endpoint identification (optional)

**Dependency chain:**
```
transport (socket: 0.0.0.0:5060)
    ↑
endpoint → aor (contact location)
        → auth (credentials)
```

**Example configuration:**
```ini
[transport-udp]
type=transport
protocol=udp
bind=0.0.0.0:5060          # Opens UDP socket on all interfaces, port 5060

[1000]
type=endpoint
transport=transport-udp     # Uses above transport
aors=aor-1000              # Where to send calls TO this endpoint
auth=auth-1000             # Credentials to check
context=from-internal      # Which dialplan context to use
allow=!all,ulaw,alaw       # Allowed codecs

[aor-1000]
type=aor
contact=sip:1000@192.168.1.102:5060  # Static contact (vs dynamic REGISTER)
max_contacts=1

[auth-1000]
type=auth
auth_type=userpass
username=1000
password=secretpass
```

### extensions.conf Structure

Dialplan execution follows priority sequence:

```ini
[context-name]
exten => extension,priority,Application(arguments)
```

**Example:**
```ini
[from-internal]
exten => 1000,1,Answer()              # Send 200 OK to caller
exten => 1000,2,Dial(PJSIP/1000,20)   # Ring extension 1000, timeout 20s
exten => 1000,3,Hangup()              # Send BYE

# Pattern matching (any 4-digit extension)
exten => _XXXX,1,Answer()
exten => _XXXX,2,Dial(PJSIP/${EXTEN},20)
exten => _XXXX,3,Hangup()
```

**Important**:
- Priorities must be sequential starting from 1 (no gaps)
- `${EXTEN}` variable contains dialed extension
- Context determines which dialplan section executes (set in endpoint config)

## System Architecture

### Process Model
- **Single process**: `/usr/sbin/asterisk` (PID 1 in container)
- **Multithreaded**: Uses pthreads for concurrency
- **Event-driven**: epoll for I/O multiplexing on sockets

### Thread Types
1. **Main thread** - Initializes modules, handles CLI
2. **I/O threads** - epoll_wait() on sockets, receives packets
3. **Channel threads** - One per active call, executes dialplan
4. **Worker threads** - Process SIP transactions, background tasks

### Call Flow (1001 calls 1000)

**Network Layer:**
```
SIP Client 1001 (192.168.1.101:5060)
    ↓ UDP packet to host 192.168.1.100:5060
Host iptables DNAT: 192.168.1.100:5060 → 172.17.0.2:5060
    ↓ Routed through docker0 bridge
Container eth0 (172.17.0.2:5060)
    ↓
Asterisk socket fd=23
```

**Asterisk Processing:**
```
1. I/O thread: epoll_wait() detects packet on socket
2. Worker thread: PJSIP parses SIP INVITE message
3. Sorcery lookup: Identifies endpoint "1001" from memory
4. Gets context: "from-internal" from endpoint config
5. PBX thread: Creates channel PJSIP/1001-00000001
6. Executes [from-internal] dialplan:
   - Priority 1: Answer() → sends SIP 200 OK
   - Priority 2: Dial(PJSIP/1000,20)
     * Looks up endpoint "1000"
     * Gets AOR contact: sip:1000@192.168.1.102:5060
     * Creates channel PJSIP/1000-00000002
     * Sends SIP INVITE to 192.168.1.102:5060
     * Waits for answer
     * Bridges RTP media between channels
   - Priority 3: Hangup() → sends SIP BYE
```

**Media Flow:**
```
After call answered, RTP packets flow:
Client 1001 (192.168.1.101:10000) ↔ Client 1000 (192.168.1.102:10002)
- 50 packets/second each direction
- 160 bytes ulaw audio per packet
- 20ms of voice per packet
```

## Protocol Deep Dive

### SIP (Session Initiation Protocol)
- **Text-based** protocol over UDP (similar to HTTP)
- **Port**: 5060 (standard)
- **Key messages**: INVITE, 200 OK, ACK, BYE
- **Headers**: Via, From, To, Call-ID, CSeq, Contact
- **Body**: SDP (Session Description Protocol) for media negotiation

### RTP (Real-time Transport Protocol)
- **Binary** protocol over UDP
- **Ports**: 10000-20000 (configurable range)
- **Packet rate**: 50 packets/second (20ms per packet)
- **Codecs**: ulaw (PCMU) or alaw (PCMA) - 8-bit compression of 14-bit PCM
- **Bandwidth**: ~80 kbit/s per call (64 kbit/s payload + headers)

### Key Concepts
- **Channel**: In-memory object representing one leg of a call
- **Bridge**: Connects two channels to flow media between them
- **Sorcery**: Asterisk's in-memory configuration database
- **AOR (Address of Record)**: Where to reach an endpoint
- **Contact**: Actual IP:port for SIP messages

## Troubleshooting Methodology

Check each layer systematically (don't guess):

**Layer 1 - Network**: Is packet arriving at host?
```bash
sudo tcpdump -i any -n 'port 5060 and host 192.168.1.101'
```

**Layer 2 - Docker**: Is packet reaching container?
```bash
docker exec asterisk tcpdump -i eth0 -n port 5060
sudo iptables -t nat -L DOCKER -n  # Check NAT rules
```

**Layer 3 - Endpoint**: Is endpoint recognized?
```bash
docker exec asterisk asterisk -rvvvvv
# Look for "endpoint identified as..."
docker exec asterisk asterisk -rx "pjsip show endpoints"
```

**Layer 4 - Dialplan**: Is dialplan executing?
```bash
# In CLI, verify:
# Executing [1000@from-internal:1] Answer()
docker exec asterisk asterisk -rx "dialplan show from-internal"
```

**Layer 5 - Routing**: Can Asterisk reach destination?
```bash
# In CLI, look for "Called PJSIP/1000"
docker exec asterisk asterisk -rx "pjsip show endpoint 1000"
docker exec asterisk asterisk -rx "pjsip show aor aor-1000"
```

## Important Notes for Implementation

### Configuration Reloading
- **Dialplan changes**: `dialplan reload` (no downtime)
- **PJSIP endpoint/AOR changes**: `module reload res_pjsip` (no downtime)
- **Transport changes** (bind address/port): **Requires full restart**

### Common Pitfalls
1. **Priorities must be sequential** - No gaps in dialplan priorities
2. **Context security** - Untrusted endpoints should use restricted contexts
3. **Codec negotiation** - Intersection of allowed codecs must not be empty
4. **Static vs dynamic contacts** - Static in config vs REGISTER for dynamic
5. **Transport restart required** - Changing bind= requires container restart

### Pattern Matching in Dialplan
- `X` = Any digit 0-9
- `Z` = Any digit 1-9
- `N` = Any digit 2-9
- `.` = Any digit one or more times
- `_` = Prefix indicating pattern (required)

### Variables Available in Dialplan
- `${EXTEN}` - Extension that was dialed
- `${CALLERID(num)}` - Caller's number
- `${CHANNEL}` - Current channel name
- `${DIALSTATUS}` - Status after Dial() (BUSY, ANSWER, NOANSWER, etc.)

## Learning Resources Referenced in README

The README provides deep dives into:
- Actual SIP message format with every header explained
- RTP packet structure and codec mathematics
- Asterisk internals (event loop, channels, module system)
- Docker networking (iptables, bridges, NAT)
- Complete call flow traced through all layers
- Codec negotiation and bandwidth calculations

When implementing or debugging, always think in terms of:
1. What network packet is sent/received?
2. What SIP message does it contain?
3. What does Asterisk do internally?
4. What configuration drives that behavior?
5. What media flows as a result?
