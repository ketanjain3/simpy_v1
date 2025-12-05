# Asterisk PJSIP Learning Project

## Purpose: Deep Understanding, Not Just Configuration

This is a **learning project** designed to help you truly understand telephony infrastructure from the ground up. The goal is NOT just to get Asterisk working, but to understand exactly what's happening at every layer - from network packets to SIP messages to Asterisk's internal processing.

**Philosophy: No Black Boxes**
- We show actual SIP messages, not just "SIP handles calls"
- We trace packets through the network stack, not just "Docker networking"
- We reveal Asterisk's internals, not just configuration files
- We work through the math for codecs, timing, and bandwidth
- Every concept is verifiable with commands you can run yourself

## What You're Actually Building

You will build a **SIP User Agent Server (UAS)** that:
- Listens for SIP messages on UDP port 5060
- Parses incoming INVITE requests to establish calls
- Routes voice packets (RTP streams over UDP) between endpoints
- Manages call state (ringing, answered, hungup)
- Runs in a Docker container for isolation

This is NOT "an Asterisk server" (too abstract). This IS "a process that opens UDP sockets, receives SIP messages, parses them, looks up routing rules, and bridges RTP streams between endpoints."

## What You'll Learn (And How You'll Verify It)

After completing this project, you'll be able to:

1. **Read raw SIP messages** - Understand every field in an INVITE, 200 OK, BYE
   - Verification: Use `tcpdump` to capture a call, explain what each header does

2. **Trace call flows layer-by-layer** - From network packet → SIP → Asterisk → configuration
   - Verification: Follow a single call through all 5 layers (network, SIP, Asterisk internals, config, media)

3. **Calculate codec bandwidth** - Work through the math for ulaw, alaw, packet rates
   - Verification: Calculate why ulaw uses exactly 50 packets/second at 160 bytes each

4. **Debug from first principles** - Systematically check each layer when something fails
   - Verification: Diagnose a "no ringing" issue by checking: packets arriving → port listening → endpoint recognized → dialplan executing → call routing

5. **Predict behavior from configuration** - Know exactly what runtime effect each config line has
   - Verification: "If I change bind=0.0.0.0:5060 to bind=127.0.0.1:5060, then..." (predict and test)

6. **Understand Docker networking internals** - See how packets route from host to container
   - Verification: Show the iptables DNAT rule Docker creates, trace packet journey

## Technology Stack (What Actually Runs)

| Component | What It Is | What It Does |
|-----------|-----------|--------------|
| **Docker** | Linux container runtime | Isolates Asterisk process with own network namespace |
| **Asterisk** | C application (asterisk daemon) | Event loop that reads UDP sockets, parses SIP, executes dialplan |
| **chan_pjsip.so** | Asterisk module (shared library) | Implements SIP channel driver using PJSIP library |
| **PJSIP library** | C++ SIP stack (libpjproject) | Handles SIP parsing, transaction state, transport layer |
| **SIP Protocol** | Text-based protocol over UDP | Messages like INVITE, 200 OK, BYE for call signaling |
| **RTP Protocol** | Binary protocol over UDP | Carries actual voice samples in 20ms packets |
| **ulaw/alaw codecs** | Audio compression algorithms | Compress 14-bit PCM to 8-bit (64 kbit/s) |

## Prerequisites

**Required:**
- Basic command line comfort (running docker, viewing logs)
- Willingness to read packet dumps and trace through logs

**Helpful but not required:**
- Basic networking (IP addresses, ports, UDP vs TCP)
- Understanding of what a process and socket are

**NOT required:**
- Prior telephony knowledge - we build from fundamentals
- Asterisk experience - we explain everything from first principles

## Project Structure

This README is organized bottom-up (low-level to high-level):

**PART 1: FUNDAMENTALS** - The raw protocols and packets
- Section 1: What you're building (network topology, processes, ports)
- Section 2: SIP Protocol (actual message format, every field explained)
- Section 3: VoIP Media (RTP packets, codecs, timing)
- Section 4: Asterisk Internals (process architecture, event loop, memory)

**PART 2: CONFIGURATION** - Mapping config to runtime behavior
- Section 5: pjsip.conf (each line's effect: what it creates, how to verify, what breaks)
- Section 6: extensions.conf (dialplan execution traced step-by-step)
- Section 7: Complete call flow (all layers shown simultaneously)

**PART 3: HANDS-ON LEARNING** - See it yourself
- Section 8: Observation tools (tcpdump, asterisk CLI, netstat)
- Section 9: Experiments (change config, predict outcome, verify)
- Section 10: Troubleshooting (diagnose from first principles)

**PART 4: DEEP DIVES** - Understanding subsystems
- Section 11: Codec mathematics (sample rates, bandwidth calculations)
- Section 12: Docker networking (iptables rules, packet routing)
- Section 13: PJSIP architecture (library layers, Asterisk integration)

**PART 5: MASTERY** - Building mental models
- Section 14: System integration (complete mental model)
- Section 15: Going deeper (next learning steps)

---

# PART 1: FUNDAMENTALS - Understanding from First Principles

## Section 1: What You're Actually Building - The Network Reality

### The Physical Setup

Here's the actual network topology you'll create:

```
┌─────────────────────────────────────────────────────┐
│ Host Machine (Linux)                                │
│ IP: 192.168.1.100                                   │
│                                                     │
│  ┌──────────────────────────────────────────────┐  │
│  │ Docker Container "asterisk"                   │  │
│  │ Container IP: 172.17.0.2                      │  │
│  │ Network Namespace: isolated                   │  │
│  │                                                │  │
│  │  ┌──────────────────────────────────────────┐ │  │
│  │  │ Process: /usr/sbin/asterisk              │ │  │
│  │  │ PID: 1 (inside container)                │ │  │
│  │  │                                           │ │  │
│  │  │ Listening Sockets:                       │ │  │
│  │  │  - UDP 0.0.0.0:5060  (SIP signaling)    │ │  │
│  │  │  - UDP 0.0.0.0:10000-20000 (RTP media)  │ │  │
│  │  └──────────────────────────────────────────┘ │  │
│  │                                                │  │
│  │  Port Mappings (iptables DNAT):               │  │
│  │  Host 5060 → Container 5060                   │  │
│  │  Host 10000-20000 → Container 10000-20000     │  │
│  └──────────────────────────────────────────────┘  │
│                                                     │
│  External SIP Clients connect to: 192.168.1.100   │
└─────────────────────────────────────────────────────┘

SIP Client 1 (Softphone)          SIP Client 2 (Softphone)
IP: 192.168.1.101                 IP: 192.168.1.102
Extension: 1001                   Extension: 1000
```

### What Actually Runs

**Inside the Docker container:**
```bash
# The process
$ ps aux
USER  PID  COMMAND
root  1    /usr/sbin/asterisk -f -U asterisk -G asterisk

# What sockets it opens
$ netstat -ulnp
Proto  Local Address      PID/Program
udp    0.0.0.0:5060       1/asterisk     # SIP signaling
udp    0.0.0.0:10000      1/asterisk     # RTP media port 1
udp    0.0.0.0:10001      1/asterisk     # RTP media port 2
...
udp    0.0.0.0:20000      1/asterisk     # RTP media port (last)
```

**What "0.0.0.0:5060" means:**
- `0.0.0.0` = Bind to ALL network interfaces (not just localhost)
- `:5060` = Port 5060 (standard SIP port, like HTTP uses 80)
- Result: Asterisk receives UDP packets sent to ANY IP on port 5060

**Why UDP, not TCP:**
- SIP can use both, but UDP is simpler and more common
- RTP must use UDP (real-time, can tolerate some packet loss)
- No connection handshake = lower latency

### Packet Flow: Where Do Packets Actually Go?

**Scenario: SIP Client 1 (192.168.1.101) calls extension 1000**

**Step 1: Client sends SIP INVITE**
```
Source: 192.168.1.101:5060
Destination: 192.168.1.100:5060  (host machine IP)
Protocol: UDP
Payload: SIP INVITE message (text)
```

**Step 2: Host receives packet on physical NIC**
```bash
# Packet arrives at eth0 (host's network interface)
$ tcpdump -i eth0 -n port 5060
01:23:45.123456 IP 192.168.1.101.5060 > 192.168.1.100.5060: UDP, length 512
```

**Step 3: iptables NAT (Docker's magic)**
```bash
# Docker created this rule when container started
$ iptables -t nat -L -n | grep 5060
DNAT  udp -- 0.0.0.0/0  0.0.0.0/0  udp dpt:5060 to:172.17.0.2:5060

# Translation happens:
# Destination changes: 192.168.1.100:5060 → 172.17.0.2:5060
```

**Step 4: Packet routed to Docker bridge**
```bash
# Host has a virtual bridge interface
$ ip addr show docker0
docker0: <BROADCAST,MULTICAST,UP>
    inet 172.17.0.1/16 brd 172.17.255.255 scope global docker0

# Packet routes through this bridge to container
```

**Step 5: Container receives packet**
```bash
# Inside container, packet arrives on eth0
$ tcpdump -i eth0 -n port 5060
01:23:45.123789 IP 192.168.1.101.5060 > 172.17.0.2.5060: UDP, length 512

# Asterisk process receives it via recvfrom() syscall on socket fd
```

**Step 6: Asterisk event loop processes it**
```
1. epoll_wait() returns (socket has data ready)
2. recvfrom() reads UDP packet into buffer
3. PJSIP library parses SIP message
4. Asterisk identifies endpoint "1001" (the caller)
5. Looks up dialplan for extension 1000
6. Executes dialplan: Answer(), Dial(PJSIP/1000)
```

**Step 7: Asterisk sends SIP INVITE to extension 1000**
```
# Reverse path through Docker NAT
Container 172.17.0.2 → Bridge → Host → Client 2 (192.168.1.102)
```

**Step 8: RTP media flows (the actual voice)**
```
# Once call is answered, separate UDP streams for audio
Client 1 (192.168.1.101:10000) ↔ Asterisk (172.17.0.2:10000) ↔ Client 2 (192.168.1.102:10002)

# 50 packets/second in each direction
# Each packet: 160 bytes of ulaw-encoded voice
```

### How to Verify This Yourself

**See the Docker network:**
```bash
$ docker network inspect bridge | grep -A 10 asterisk
"Name": "asterisk",
"IPv4Address": "172.17.0.2/16"
```

**See the iptables rules Docker created:**
```bash
$ sudo iptables -t nat -L DOCKER -n --line-numbers
Chain DOCKER
1  DNAT  udp  --  0.0.0.0/0  0.0.0.0/0  udp dpt:5060 to:172.17.0.2:5060
2  DNAT  udp  --  0.0.0.0/0  0.0.0.0/0  udp dpt:10000 to:172.17.0.2:10000
...
```

**See Asterisk's listening sockets:**
```bash
$ docker exec asterisk netstat -ulnp | grep asterisk
udp  0.0.0.0:5060   0.0.0.0:*  1/asterisk
```

**Trace a packet's journey:**
```bash
# On host: see packet arrive
$ sudo tcpdump -i any -n 'port 5060 and host 192.168.1.101' -v

# Inside container: see translated packet
$ docker exec asterisk tcpdump -i eth0 -n port 5060 -v
```

### What This Means

When you "run Asterisk in Docker":
1. A Linux process starts (asterisk daemon)
2. It calls `socket()` and `bind()` to create UDP sockets
3. It calls `epoll_wait()` in a loop to detect incoming packets
4. Docker creates iptables rules to route host port → container port
5. Packets arrive, Asterisk parses them, makes routing decisions
6. Asterisk sends new packets based on configuration rules

This is NOT "magic Docker networking". This IS:
- Standard Linux sockets (UDP/IP)
- iptables NAT (DNAT/SNAT rules)
- Network namespaces (container isolation)
- Event-driven I/O (epoll for multiple sockets)

---

## Section 2: SIP Protocol - The Raw Reality

### What SIP Actually Is

SIP (Session Initiation Protocol) is a **text-based protocol** sent over UDP (usually). It looks similar to HTTP - headers and a body, all in plain text.

**Not**: "SIP initiates calls"
**But**: "SIP is a request/response protocol where clients send text messages like INVITE, and servers respond with numeric codes like 200 OK"

### Actual SIP Message: INVITE

Here's what Client 1 sends when calling extension 1000:

```
INVITE sip:1000@192.168.1.100 SIP/2.0
Via: SIP/2.0/UDP 192.168.1.101:5060;branch=z9hG4bK776asdhds;rport
Max-Forwards: 70
From: "Alice" <sip:1001@192.168.1.100>;tag=1928301774
To: "Bob" <sip:1000@192.168.1.100>
Call-ID: a84b4c76e66710@192.168.1.101
CSeq: 314159 INVITE
Contact: <sip:1001@192.168.1.101:5060>
Content-Type: application/sdp
Content-Length: 142

v=0
o=1001 53655765 2353687637 IN IP4 192.168.1.101
s=-
c=IN IP4 192.168.1.101
t=0 0
m=audio 10000 RTP/AVP 0 8
a=rtpmap:0 PCMU/8000
a=rtpmap:8 PCMA/8000
```

### Breaking Down Every Field

**Request Line:**
```
INVITE sip:1000@192.168.1.100 SIP/2.0
```
- `INVITE` = Method (like HTTP GET/POST)
- `sip:1000@192.168.1.100` = Request-URI (who you're calling)
  - `1000` = extension number
  - `192.168.1.100` = SIP server address (Asterisk)
- `SIP/2.0` = Protocol version

**Via Header:**
```
Via: SIP/2.0/UDP 192.168.1.101:5060;branch=z9hG4bK776asdhds;rport
```
- `SIP/2.0/UDP` = Protocol and transport
- `192.168.1.101:5060` = Where to send responses (my address)
- `branch=z9hG4bK776asdhds` = Transaction identifier (unique per request)
  - Must start with "z9hG4bK" (magic cookie for RFC 3261 compliance)
  - Random string after that
- `rport` = "Please tell me what port you saw" (for NAT traversal)

**Why Via matters**: Responses follow the Via trail back to sender

**From Header:**
```
From: "Alice" <sip:1001@192.168.1.100>;tag=1928301774
```
- `"Alice"` = Display name (human-readable, optional)
- `sip:1001@192.168.1.100` = Caller's SIP URI
  - `1001` = My extension
  - `192.168.1.100` = My SIP server
- `tag=1928301774` = Dialog identifier (random, stays same for whole call)

**Why tag matters**: Distinguishes multiple calls to same number

**To Header:**
```
To: "Bob" <sip:1000@192.168.1.100>
```
- `"Bob"` = Display name for callee
- `sip:1000@192.168.1.100` = Who we're calling
- No tag yet! (Callee adds tag in response)

**Call-ID Header:**
```
Call-ID: a84b4c76e66710@192.168.1.101
```
- Globally unique identifier for this call
- Format: `random@my-ip`
- Same Call-ID for all messages in this call (INVITE, ACK, BYE)

**Why Call-ID matters**: Tracks the call across all messages

**CSeq Header:**
```
CSeq: 314159 INVITE
```
- `314159` = Sequence number (starts random, increments with each new request)
- `INVITE` = Method this sequence number applies to
- Responses echo back the same CSeq

**Why CSeq matters**: Detects retransmissions and out-of-order packets

**Contact Header:**
```
Contact: <sip:1001@192.168.1.101:5060>
```
- My direct IP address for future requests
- Bypasses any proxies
- Used for ACK and BYE messages

**Content-Type and Content-Length:**
```
Content-Type: application/sdp
Content-Length: 142
```
- Message has a body (SDP)
- Body is 142 bytes long

**SDP Body (Session Description Protocol):**
```
v=0                                          # Version
o=1001 53655765 2353687637 IN IP4 192.168.1.101  # Origin (who, session id, IP)
s=-                                          # Session name (none)
c=IN IP4 192.168.1.101                       # Connection info (my IP for media)
t=0 0                                        # Time (0 0 = permanent)
m=audio 10000 RTP/AVP 0 8                    # Media: audio, port 10000, codecs 0,8
a=rtpmap:0 PCMU/8000                         # Codec 0 = PCMU (ulaw) at 8kHz
a=rtpmap:8 PCMA/8000                         # Codec 8 = PCMA (alaw) at 8kHz
```

**What SDP does**: Negotiates media parameters
- **Where to send audio**: 192.168.1.101:10000
- **What codecs I support**: ulaw (0) and alaw (8)
- **Sample rate**: 8000 Hz

### Asterisk's Response: 100 Trying

```
SIP/2.0 100 Trying
Via: SIP/2.0/UDP 192.168.1.101:5060;branch=z9hG4bK776asdhds;rport=5060;received=192.168.1.101
From: "Alice" <sip:1001@192.168.1.100>;tag=1928301774
To: "Bob" <sip:1000@192.168.1.100>
Call-ID: a84b4c76e66710@192.168.1.101
CSeq: 314159 INVITE
Content-Length: 0
```

**What changed:**
- Status line: `SIP/2.0 100 Trying` (like HTTP 100 Continue)
- Via header gained: `rport=5060` and `received=192.168.1.101` (Asterisk telling client what it saw)
- No To tag yet (provisional response)
- No body

**What this means**: "I got your INVITE, I'm processing it, don't retransmit"

### Asterisk's Response: 180 Ringing

```
SIP/2.0 180 Ringing
Via: SIP/2.0/UDP 192.168.1.101:5060;branch=z9hG4bK776asdhds;rport=5060;received=192.168.1.101
From: "Alice" <sip:1001@192.168.1.100>;tag=1928301774
To: "Bob" <sip:1000@192.168.1.100>;tag=as7d8a9s7d
Call-ID: a84b4c76e66710@192.168.1.101
CSeq: 314159 INVITE
Contact: <sip:1000@172.17.0.2:5060>
Content-Length: 0
```

**What changed:**
- Status: `180 Ringing`
- To header gained tag: `tag=as7d8a9s7d` (Asterisk generated this)
- Contact header: Asterisk's address for future requests

**What this means**: "I'm ringing extension 1000's phone"

### Asterisk's Response: 200 OK

```
SIP/2.0 200 OK
Via: SIP/2.0/UDP 192.168.1.101:5060;branch=z9hG4bK776asdhds;rport=5060;received=192.168.1.101
From: "Alice" <sip:1001@192.168.1.100>;tag=1928301774
To: "Bob" <sip:1000@192.168.1.100>;tag=as7d8a9s7d
Call-ID: a84b4c76e66710@192.168.1.101
CSeq: 314159 INVITE
Contact: <sip:1000@172.17.0.2:5060>
Content-Type: application/sdp
Content-Length: 138

v=0
o=1000 53655766 2353687638 IN IP4 192.168.1.102
s=-
c=IN IP4 192.168.1.102
t=0 0
m=audio 10002 RTP/AVP 0
a=rtpmap:0 PCMU/8000
```

**What changed:**
- Status: `200 OK` (call answered!)
- SDP body: Extension 1000's media info
  - IP: 192.168.1.102
  - Port: 10002
  - Codec chosen: 0 (PCMU/ulaw) - intersection of offered codecs

**What this means**: "Extension 1000 answered, send audio to 192.168.1.102:10002 using ulaw"

### Client's ACK

```
ACK sip:1000@172.17.0.2:5060 SIP/2.0
Via: SIP/2.0/UDP 192.168.1.101:5060;branch=z9hG4bKnashds8
From: "Alice" <sip:1001@192.168.1.100>;tag=1928301774
To: "Bob" <sip:1000@192.168.1.100>;tag=as7d8a9s7d
Call-ID: a84b4c76e66710@192.168.1.101
CSeq: 314159 ACK
Content-Length: 0
```

**What changed:**
- Method: `ACK` (acknowledges the 200 OK)
- Request-URI: Uses Contact from 200 OK
- CSeq: Same number, but method is ACK
- New branch parameter (ACK is a new transaction)

**What this means**: "I got your 200 OK, call is established"

**Now: RTP packets flow bidirectionally for voice**

### Ending the Call: BYE

```
BYE sip:1000@172.17.0.2:5060 SIP/2.0
Via: SIP/2.0/UDP 192.168.1.101:5060;branch=z9hG4bKnashds9
From: "Alice" <sip:1001@192.168.1.100>;tag=1928301774
To: "Bob" <sip:1000@192.168.1.100>;tag=as7d8a9s7d
Call-ID: a84b4c76e66710@192.168.1.101
CSeq: 314160 BYE
Content-Length: 0
```

**What changed:**
- Method: `BYE`
- CSeq: 314160 (incremented from INVITE's 314159)

**Response:**
```
SIP/2.0 200 OK
```

**What this means**: "I'm hanging up" → "OK, bye"

### How to See This Yourself

**Capture SIP messages:**
```bash
$ sudo tcpdump -i any -n -A 'port 5060'
# -A shows ASCII (readable SIP text)
# Make a call and watch the messages appear
```

**Inside Asterisk CLI:**
```bash
$ docker exec -it asterisk asterisk -rvvvvv
# -rvvvvv = remote console, very very very verbose
```

When you make a call, you'll see:
```
<--- SIP INVITE from 192.168.1.101:5060 --->
<--- Sending 100 Trying to 192.168.1.101:5060 --->
<--- Sending 180 Ringing to 192.168.1.101:5060 --->
<--- Sending 200 OK to 192.168.1.101:5060 --->
```

### What This Reveals

SIP is NOT magic. It's:
- Text messages over UDP
- Request/response like HTTP
- Headers that track call state (Call-ID, tags, CSeq)
- SDP body that negotiates media (codecs, IP, port)

When Asterisk "handles a call":
1. Receives UDP packet on port 5060
2. Parses text to extract headers
3. Looks up endpoint by From header or IP
4. Checks dialplan for extension in Request-URI
5. Sends new SIP messages based on dialplan rules
6. Bridges RTP once call is answered

---

## Section 3: VoIP Media - What Actually Carries Your Voice

### Why SIP and RTP Are Separate

**SIP** (port 5060) = **Signaling** = "I want to call you", "I'm ringing", "I answered", "Goodbye"
**RTP** (ports 10000-20000) = **Media** = The actual voice packets flowing 50 times per second

**Why separate?**
1. Different requirements:
   - SIP needs reliability (retransmit if lost)
   - RTP needs low latency (drop old packets, don't retransmit)

2. Different paths:
   - SIP can go through proxies
   - RTP goes peer-to-peer when possible (better latency)

3. Different frequencies:
   - SIP: ~5-10 messages for entire call setup/teardown
   - RTP: 50 packets/second × duration of call

### The RTP Packet Structure

Here's an actual RTP packet (hexdump):

\`\`\`
0000: 80 00 00 a3 00 00 1f 40 12 34 56 78  ......@.4Vx
0000: ff fe fd fc fb fa f9 f8 f7 f6 f5 f4  ............
0000: (160 bytes of ulaw audio data)
\`\`\`

**Breaking it down (RTP header):**

\`\`\`
Byte 0:  0x80 = 10000000 (binary)
         ^^^  = Version 2
            ^^ = No padding, no extension, no CSRC

Byte 1:  0x00 = 00000000 (binary)
         ^     = Not a marker
          ^^^^^^^ = Payload type 0 (PCMU/ulaw)

Bytes 2-3:  0x00a3 = Sequence number 163
            - Increments by 1 for each packet
            - Receiver uses this to detect lost packets
            - Wraps around at 65535

Bytes 4-7:  0x00001f40 = Timestamp 8000
            - Increases by 160 each packet (20ms worth of samples)
            - Sample rate 8000 Hz × 0.020 seconds = 160 samples
            - Used for jitter buffer and synchronization

Bytes 8-11: 0x12345678 = SSRC (Synchronization Source)
            - Random identifier for this RTP stream
            - Stays same for duration of call
            - Different for each participant
\`\`\`

**Then: 160 bytes of audio payload (ulaw-encoded samples)**

### The Voice Pipeline: Microphone to Network

**Step 1: Analog sound**
\`\`\`
Your voice → Microphone → Analog electrical signal (voltage over time)
\`\`\`

**Step 2: Analog-to-Digital Conversion (ADC)**
\`\`\`
Sampling rate: 8000 samples/second
Bit depth: 14-bit linear PCM (before compression)
Output: Digital samples representing amplitude
\`\`\`

**Why 8000 samples/second?**
- Nyquist theorem: Sample rate must be 2× highest frequency
- Human voice: ~300 Hz to 3400 Hz (3.4 kHz bandwidth)
- Nyquist: Need 2 × 3.4 kHz = 6.8 kHz minimum
- Standard chose: 8000 Hz (provides some margin)

**Step 3: Compression (ulaw encoding)**
\`\`\`
Input: 14-bit linear samples (-8192 to +8191)
Output: 8-bit compressed samples (0 to 255)
Algorithm: Logarithmic compression (more precision for quiet sounds)
\`\`\`

**Why compress?**
- 14 bits = 14,000 bits/second × 8000 samples = 112 kbit/s
- 8 bits = 8 bits/sample × 8000 samples = 64 kbit/s
- Saves bandwidth, sounds nearly identical

**Step 4: Packetization**
\`\`\`
Frame duration: 20ms (standard)
Samples per frame: 8000 samples/s × 0.020s = 160 samples
Bytes per packet: 160 samples × 1 byte/sample = 160 bytes
Packet rate: 1000ms / 20ms = 50 packets/second
\`\`\`

**Why 20ms packets?**
- Too small (5ms): Too much overhead (more headers relative to payload)
- Too large (40ms): Too much latency, noticeable delay
- 20ms: Sweet spot for voice quality vs bandwidth efficiency

**Step 5: Add RTP header**
\`\`\`
RTP header: 12 bytes
Payload: 160 bytes
Total RTP packet: 172 bytes
\`\`\`

**Step 6: Add UDP header**
\`\`\`
UDP header: 8 bytes
Total: 180 bytes
\`\`\`

**Step 7: Add IP header**
\`\`\`
IP header: 20 bytes (IPv4)
Total packet on wire: 200 bytes
\`\`\`

**Step 8: Send to network**
\`\`\`
200 bytes × 50 packets/second = 10,000 bytes/second = 80 kbit/s

Breakdown:
- Payload (voice): 64 kbit/s
- RTP header: 4.8 kbit/s (12 bytes × 50 pps × 8 bits)
- UDP header: 3.2 kbit/s (8 bytes × 50 pps × 8 bits)
- IP header: 8 kbit/s (20 bytes × 50 pps × 8 bits)
Total: 80 kbit/s per call
\`\`\`


### Codec Negotiation: How Endpoints Agree

**Scenario: Client 1 calls Client 2**

**Step 1: Client 1 offers codecs in SIP INVITE (SDP)**
```
m=audio 10000 RTP/AVP 0 8
a=rtpmap:0 PCMU/8000      # ulaw
a=rtpmap:8 PCMA/8000      # alaw
```
Translation: "I support ulaw and alaw"

**Step 2: Asterisk receives offer, checks config**
```
allow=!all,ulaw,alaw    # Only ulaw and alaw allowed
```

**Step 3: Client 2 answers (200 OK with SDP)**
```
m=audio 10002 RTP/AVP 0     # Chooses ulaw
a=rtpmap:0 PCMU/8000
```
Translation: "I choose ulaw"

**Step 4: All parties use ulaw**
```
Client 1 → RTP packets with payload type 0 (ulaw)
Client 2 → RTP packets with payload type 0 (ulaw)
Asterisk → No transcoding needed (same codec both sides)
```

### How to See RTP in Action

**Capture RTP packets:**
```bash
$ sudo tcpdump -i any -n 'udp port 10000' -X
# -X shows hexdump

During a call:
01:23:45.123456 IP 192.168.1.101.10000 > 192.168.1.102.10002: UDP, length 172
0x0000:  4500 00c8 1234 0000 4011 abcd c0a8 0165
0x0010:  c0a8 0166 2710 2712 00b4 0000 8000 00a3
         ^^^^^^^^ ^^^^^^^^ (RTP header)
0x0020:  00001f40 12345678 fffefdfc fbfaf9f8
         ^^^^^^^^ ^^^^^^^^ (timestamp, SSRC)
0x0030:  (160 bytes of voice data...)
```

**See RTP stats in Asterisk:**
```bash
$ docker exec asterisk asterisk -rx "rtp show stats"

SSRC: 0x12345678
Packets sent: 5000
Packets received: 4995
Packets lost: 5 (0.1%)
Jitter: 2.3 ms
```

**Decode with Wireshark:**
```bash
$ sudo tcpdump -i any -n -w /tmp/call.pcap port 5060 or portrange 10000-20000

# Open in Wireshark:
# Telephony → RTP → Show All Streams → Analyze → Play Stream
# You can actually listen to the captured voice!
```

### What This Means

RTP is NOT magic voice streaming. It's:
- UDP packets sent 50 times/second
- Each packet contains 20ms of voice (160 samples)
- Compressed from 14-bit to 8-bit (ulaw/alaw)
- Sequenced and timestamped for ordering
- Buffered to smooth network jitter
- Separate from SIP (different ports, different purpose)

---

## Section 4: How Asterisk Actually Works Internally

### Process Architecture

**What's actually running:**
```bash
$ docker exec asterisk ps aux
USER  PID  COMMAND
root  1    /usr/sbin/asterisk -f -U asterisk -G asterisk
```

- **Single process** (not multiple daemons)
- **Multithreaded** (uses pthreads for concurrency)
- **Event-driven** (epoll for I/O multiplexing)

### Thread Model

**Thread types:**

1. **Main thread** - Initializes modules, handles CLI
2. **I/O threads** - epoll_wait() on sockets, receives packets
3. **Channel threads** - One per active call, executes dialplan
4. **Worker threads** - Process SIP transactions, background tasks

**Example with 2 simultaneous calls:**
```
Main thread → Always running

I/O thread → epoll_wait() on sockets
             ↓ (SIP packet arrives)
             Wakes up worker thread

Channel thread 1 → Executing dialplan for call #1
Channel thread 2 → Executing dialplan for call #2
```

### Module System

**Asterisk core is minimal. Modules provide functionality:**

```bash
$ docker exec asterisk ls /usr/lib/asterisk/modules/ | grep -E '^(app|chan|res|codec)_'
app_dial.so              # Dial() application
chan_pjsip.so            # PJSIP channel driver
res_pjsip.so             # PJSIP core resources
codec_ulaw.so            # ulaw codec
```

**Module types:**
- **chan_*.so** - Protocol drivers (SIP, DAHDI, IAX2)
- **app_*.so** - Dialplan applications (Dial, Answer, Playback)
- **res_*.so** - Core resources (PJSIP stack, databases)
- **codec_*.so** - Audio transcoding (ulaw, alaw, G.729)

**See loaded modules:**
```bash
$ docker exec asterisk asterisk -rx "module show like pjsip"
Module                Use Count  Status
res_pjsip.so          15         Running
chan_pjsip.so         5          Running
```

### Configuration Storage (Sorcery)

**How Asterisk stores config in memory:**

```
Configuration file (pjsip.conf)
         ↓
   Parsed at startup
         ↓
   Stored in Sorcery (in-memory database)
         ↓
   Retrieved as objects when needed
```

**Example: Looking up endpoint "1000"**
```bash
$ docker exec asterisk asterisk -rx "pjsip show endpoint 1000"
Endpoint:  1000
Transport:  transport-udp
Context:    from-internal
Codecs:     (ulaw|alaw)
```

This data came from memory (Sorcery), originally from pjsip.conf `[1000]` section.

### Event Loop (How Asterisk Detects Activity)

**Core mechanism: epoll (Linux I/O multiplexing)**

Simplified flow:
```
1. Asterisk opens UDP socket for port 5060
2. Adds socket to epoll (event monitoring)
3. Calls epoll_wait() - blocks until data arrives
4. SIP packet arrives on network
5. epoll_wait() returns: "socket 5060 has data"
6. Asterisk calls recvfrom() to read packet
7. Processes SIP message
8. Goes back to epoll_wait()
```

**Why this matters:**
- Can monitor thousands of sockets efficiently
- Only wakes up when data actually arrives
- Much better than polling or thread-per-socket

### Channel State Machine

**What is a channel?**
- In-memory object representing one leg of a call
- Has state (Down, Ringing, Up, Busy)
- Executes dialplan
- Bridges to other channels for media

**States during a call:**
```
Caller (1001) calls 1000:

Channel/1001:
  DOWN → DIALING (sending INVITE)
  → RINGING (got 180 Ringing)
  → UP (got 200 OK, answered)
  → HANGUP (sent BYE)
  → DOWN (destroyed)

Channel/1000:
  DOWN → RING (got INVITE)
  → UP (answered, sent 200 OK)
  → HANGUP (got BYE)
  → DOWN (destroyed)
```

**See active channels:**
```bash
$ docker exec asterisk asterisk -rx "core show channels verbose"
Channel                 State   Application
PJSIP/1001-00000001     Up      Dial(PJSIP/1000,20)
PJSIP/1000-00000002     Up      AppDial(Outgoing Line)
```

### Dialplan Execution

**How dialplan runs:**

```
[from-internal]
exten => 1000,1,Answer()
exten => 1000,2,Dial(PJSIP/1000,20)
exten => 1000,3,Hangup()
```

**Execution flow:**
1. SIP INVITE arrives for extension 1000
2. Asterisk looks up endpoint's context: `from-internal`
3. Searches [from-internal] for "1000"
4. Executes priority 1: Answer()
   - Sends 200 OK to caller
5. Executes priority 2: Dial(PJSIP/1000,20)
   - Creates outbound channel to extension 1000
   - Sends INVITE
   - Waits up to 20 seconds
   - Bridges media when answered
   - Blocks until call ends
6. Executes priority 3: Hangup()
   - Sends BYE to both sides

**See execution in real-time:**
```bash
$ docker exec asterisk asterisk -rvvvvv
# Make a call, watch the output:

Executing [1000@from-internal:1] Answer("PJSIP/1001-00000001", "")
Executing [1000@from-internal:2] Dial("PJSIP/1001-00000001", "PJSIP/1000,20")
Called PJSIP/1000
PJSIP/1000-00000002 is ringing
PJSIP/1000-00000002 answered PJSIP/1001-00000001
Executing [1000@from-internal:3] Hangup("PJSIP/1001-00000001", "")
```

### What This Reveals

Asterisk is NOT a black box. It's:
- A multithreaded C application
- Using epoll for efficient socket monitoring
- Loading functionality from modules (.so files)
- Storing config in memory (Sorcery)
- Executing dialplan step-by-step
- Managing call state with channels

When a call happens:
1. I/O thread: epoll_wait() detects SIP packet
2. Worker thread: Parses SIP, looks up endpoint
3. PBX thread: Creates channel, executes dialplan
4. Dial(): Creates second channel, bridges them
5. Bridge: Forwards RTP between channels
6. Hangup: Sends BYE, frees memory

---

# PART 2: CONFIGURATION - Mapping Config to Runtime Behavior

This part shows exactly what each configuration line does at runtime - what processes start, what sockets open, what objects are created in memory.

## Section 5: pjsip.conf - What Each Line Actually Does

### Configuration Object Types

PJSIP configuration has several object types that reference each other:

1. **transport** - UDP/TCP socket binding
2. **endpoint** - Represents a SIP user/device
3. **aor** (Address of Record) - Contact information storage
4. **auth** - Authentication credentials
5. **identify** - IP-based endpoint identification

**Dependency chain:**
```
transport (foundational - socket binding)
    ↑
endpoint → aor (contact location)
        → auth (credentials)
        → identify (optional - IP matching)
```

### Transport Configuration

**Config:**
```ini
[transport-udp]
type=transport
protocol=udp
bind=0.0.0.0:5060
```

**What this does at runtime:**
```
1. res_pjsip.so loads this config
2. Creates pjsip_transport object in memory
3. Calls socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
4. Calls bind(sockfd, 0.0.0.0:5060)
5. Adds socket to epoll monitoring
6. Socket is now listening for SIP messages
```

**Verify it worked:**
```bash
$ docker exec asterisk netstat -ulnp | grep 5060
udp  0.0.0.0:5060  0.0.0.0:*  1/asterisk

$ docker exec asterisk ss -ulnp | grep asterisk
UNCONN  0.0.0.0:5060  0.0.0.0:*  users:(("asterisk",pid=1,fd=23))
```

**What breaks if removed:**
- No UDP socket on 5060
- SIP clients can't connect
- All endpoints fail (they reference this transport)

**Key parameters explained:**
- `bind=0.0.0.0:5060` - All interfaces, port 5060
- `bind=127.0.0.1:5060` - Only localhost (can't receive external)
- `bind=0.0.0.0:5061` - Different port (clients must use 5061)

### Auth Configuration

**Config:**
```ini
[auth-1000]
type=auth
auth_type=userpass
username=1000
password=secretpass
```

**What this does:**
- Creates auth object in Sorcery memory database
- Referenced by endpoint for authentication
- Used during SIP REGISTER and INVITE

**When it's used:**
```
Client sends REGISTER/INVITE without auth
→ Asterisk sends 401 Unauthorized with challenge
→ Client resends with Authorization header
→ Asterisk checks username/password against this auth object
→ If match: Accept, If not: Reject
```

**See auth objects:**
```bash
$ docker exec asterisk asterisk -rx "pjsip show auths"
Auth:  auth-1000
  Username:  1000
  Password:  <hidden>
```

### AOR Configuration

**Config:**
```ini
[aor-1000]
type=aor
max_contacts=1
contact=sip:1000@192.168.1.102:5060
```

**What this does:**
- Stores "where to reach extension 1000"
- `contact=` sets static location (vs dynamic REGISTER)
- `max_contacts=1` allows only one device

**When it's used:**
```
Dial(PJSIP/1000) executes:
1. Look up endpoint "1000"
2. Get endpoint's AOR: "aor-1000"
3. Get contact from AOR: "sip:1000@192.168.1.102:5060"
4. Send INVITE to that contact
```

**See AORs:**
```bash
$ docker exec asterisk asterisk -rx "pjsip show aors"
AOR:  aor-1000
  Contacts:  sip:1000@192.168.1.102:5060
```

**Dynamic vs Static:**
- **Static** (`contact=` in config): Contact never changes
- **Dynamic** (no `contact=`): Client must REGISTER to tell Asterisk its IP

### Endpoint Configuration

**Config:**
```ini
[1000]
type=endpoint
context=from-internal
transport=transport-udp
aors=aor-1000
auth=auth-1000
allow=!all,ulaw,alaw
```

**What this does:**
- Creates endpoint object in memory
- Links to transport, AOR, auth
- Sets allowed codecs
- Defines which dialplan context to use

**Runtime effect:**
```
SIP INVITE arrives:
1. Asterisk identifies endpoint "1000" (by IP or credentials)
2. Loads endpoint object from Sorcery
3. Gets context: "from-internal"
4. Executes dialplan in [from-internal]
5. Gets allowed codecs for negotiation
6. Uses transport for sending responses
```

**See endpoints:**
```bash
$ docker exec asterisk asterisk -rx "pjsip show endpoints"
Endpoint:  1000
Transport:  transport-udp
Aor:  aor-1000
Context:  from-internal
Codecs:  (ulaw|alaw)
```

**Key parameters:**
- `context` - Which dialplan section ([from-internal], [from-external])
- `aors` - Where to send calls to this endpoint
- `auth` - What credentials to check
- `allow` - Codec negotiation (`!all,ulaw` = only ulaw)

### Complete Example: Two Endpoints

**Config:**
```ini
[transport-udp]
type=transport
protocol=udp
bind=0.0.0.0:5060

[1000]
type=endpoint
transport=transport-udp
aors=aor-1000
context=from-internal
allow=!all,ulaw,alaw

[aor-1000]
type=aor
contact=sip:1000@192.168.1.102:5060
max_contacts=1

[1001]
type=endpoint
transport=transport-udp
aors=aor-1001
context=from-internal
allow=!all,ulaw,alaw

[aor-1001]
type=aor
contact=sip:1001@192.168.1.101:5060
max_contacts=1
```

**What happens at startup:**
1. Asterisk opens UDP socket 0.0.0.0:5060
2. Creates endpoint objects for 1000 and 1001 in memory
3. Creates AOR objects with static contacts
4. Ready to receive calls

**What happens during a call (1001 → 1000):**
1. SIP INVITE from 192.168.1.101:5060 arrives
2. Identifies as endpoint "1001" (by IP)
3. Gets context: "from-internal"
4. Executes [from-internal] dialplan
5. Dial(PJSIP/1000) looks up endpoint "1000"
6. Gets AOR contact: 192.168.1.102:5060
7. Sends INVITE to that address
8. Bridges media between them

### Reload vs Restart

**Reload (no downtime):**
```bash
$ docker exec asterisk asterisk -rx "module reload res_pjsip"
# Reloads pjsip.conf, active calls continue
```

**Restart (drops all calls):**
```bash
$ docker restart asterisk
# Asterisk process stops and starts, all calls drop
```

**What can be reloaded:**
- Endpoint changes (context, codecs)
- AOR changes (contact addresses)
- New endpoints

**What requires restart:**
- Transport changes (bind address/port)
- Module loading/unloading

---

## Section 6: extensions.conf - Execution Flow Revealed

### Dialplan Structure

**Basic format:**
```
[context-name]
exten => extension,priority,Application(arguments)
```

**Example:**
```ini
[from-internal]
exten => 1000,1,Answer()
exten => 1000,2,Dial(PJSIP/1000,20)
exten => 1000,3,Hangup()
```

**What each part means:**
- `[from-internal]` - Context (namespace for extensions)
- `1000` - Extension number (what was dialed)
- `1,2,3` - Priority (execution order, must start at 1)
- `Answer()` - Application to execute
- `PJSIP/1000,20` - Arguments to the application

### Step-by-Step Execution

**When SIP INVITE arrives for extension 1000:**

**Step 1: Asterisk gets the context**
```
1. Identifies calling endpoint (e.g., "1001")
2. Looks up endpoint config: context=from-internal
3. Opens [from-internal] section in extensions.conf
```

**Step 2: Finds matching extension**
```
Searches [from-internal] for:
  exten => 1000,1,...

Found! Starts execution at priority 1
```

**Step 3: Executes priority 1 - Answer()**
```
Answer() application:
- Sends SIP "200 OK" to caller
- Starts early media (can play audio now)

CLI output:
Executing [1000@from-internal:1] Answer("PJSIP/1001-00000001", "")
```

**Step 4: Executes priority 2 - Dial()**
```
Dial(PJSIP/1000,20) does:
1. Creates new channel: PJSIP/1000-00000002
2. Looks up endpoint "1000" in pjsip.conf
3. Gets AOR contact: sip:1000@192.168.1.102:5060
4. Sends SIP INVITE to that address
5. Waits up to 20 seconds for answer
6. If answered: Bridges the channels (RTP flows)
7. Blocks until call ends

CLI output:
Executing [1000@from-internal:2] Dial("PJSIP/1001-00000001", "PJSIP/1000,20")
Called PJSIP/1000
PJSIP/1000-00000002 is ringing
PJSIP/1000-00000002 answered PJSIP/1001-00000001
```

**Step 5: Dial() returns when call ends**
```
Either party hangs up
→ Dial() returns control to dialplan
→ Moves to priority 3
```

**Step 6: Executes priority 3 - Hangup()**
```
Hangup() application:
- Sends SIP BYE to both parties
- Destroys channels
- Frees memory

CLI output:
Executing [1000@from-internal:3] Hangup("PJSIP/1001-00000001", "")
```

### Pattern Matching

**Instead of listing every extension:**
```ini
[from-internal]
; Match any 4-digit extension (1000-9999)
exten => _XXXX,1,Answer()
exten => _XXXX,2,Dial(PJSIP/${EXTEN},20)
exten => _XXXX,3,Hangup()
```

**Pattern symbols:**
- `X` - Any digit 0-9
- `Z` - Any digit 1-9
- `N` - Any digit 2-9
- `.` - Any digit one or more times
- `_` - Prefix for patterns

**Variables:**
- `${EXTEN}` - The extension that was dialed
- `${CALLERID(num)}` - Caller's number
- `${CHANNEL}` - Current channel name

**Example with variable:**
```
User dials 1000:
exten => _XXXX,2,Dial(PJSIP/${EXTEN},20)
              becomes: Dial(PJSIP/1000,20)
```

### Special Extensions

**Handle failures:**
```ini
[from-internal]
exten => _XXXX,1,Dial(PJSIP/${EXTEN},20)
exten => _XXXX,2,Hangup()

; If Dial() fails (busy, no answer, doesn't exist)
exten => _XXXX,102,Playback(user-not-available)
exten => _XXXX,103,Hangup()
```

Priority 102 = priority 2 + 100 (jump on failure)

**Better way (modern):**
```ini
[from-internal]
exten => _XXXX,1,Dial(PJSIP/${EXTEN},20)
exten => _XXXX,2,GotoIf($["${DIALSTATUS}" = "BUSY"]?busy:unavail)
exten => _XXXX,3(busy),Playback(busy)
exten => _XXXX,4(unavail),Playback(user-not-available)
exten => _XXXX,5,Hangup()
```

### Contexts and Security

**Why contexts matter:**
```ini
[from-internal]
; Trusted users can call anywhere
exten => _XXXX,1,Dial(PJSIP/${EXTEN})
exten => _1NXXNXXXXXX,1,Dial(SIP/trunk/${EXTEN})  ; Long distance

[from-external]
; Untrusted (internet) can only reach specific numbers
exten => 1000,1,Dial(PJSIP/1000)  ; Only this extension
```

**Endpoint sets context:**
```ini
[1001]
type=endpoint
context=from-internal    ; Trusted user

[guest]
type=endpoint
context=from-external    ; Untrusted
```

When endpoint "1001" calls, dialplan executes in `[from-internal]`.
When endpoint "guest" calls, dialplan executes in `[from-external]`.

### How to Test Dialplan

**Check syntax:**
```bash
$ docker exec asterisk asterisk -rx "dialplan show from-internal"
[ Context 'from-internal' created by 'pbx_config' ]
  '_XXXX' =>            1. Answer()                        [pbx_config]
                        2. Dial(PJSIP/${EXTEN},20)        [pbx_config]
                        3. Hangup()                        [pbx_config]
```

**Reload without restart:**
```bash
$ docker exec asterisk asterisk -rx "dialplan reload"
Dialplan reloaded.
```

**Trace execution:**
```bash
$ docker exec asterisk asterisk -rvvvvv
# Make a call, watch each priority execute
```

---

## Section 7: Complete Call Flow - Layer by Layer

This section shows ALL layers simultaneously during a call from 1001 to 1000.

### Timeline: Every Event in Order

```
t=0ms: CLIENT 1001 INITIATES CALL
  Layer 1 (Network):
    UDP packet 192.168.1.101:5060 → 192.168.1.100:5060

  Layer 2 (SIP):
    INVITE sip:1000@192.168.1.100 SIP/2.0
    From: <sip:1001@192.168.1.100>
    To: <sip:1000@192.168.1.100>

  Layer 3 (Asterisk):
    epoll_wait() returns (socket 5060 has data)
    recvfrom() reads packet
    PJSIP parses INVITE message

  Layer 4 (Config):
    Identifies endpoint: "1001" (by IP 192.168.1.101)
    Loads endpoint from pjsip.conf
    Gets context: "from-internal"

  Layer 5 (Dialplan):
    Searches [from-internal] for extension 1000
    Creates channel: PJSIP/1001-00000001


t=10ms: ASTERISK PROCESSES INVITE
  Layer 3 (Asterisk):
    Creates PBX thread for this call
    Starts executing dialplan

  Layer 5 (Dialplan):
    Executing [1000@from-internal:1] Answer()


t=15ms: ASTERISK SENDS 100 TRYING
  Layer 2 (SIP):
    SIP/2.0 100 Trying

  Layer 1 (Network):
    UDP packet 192.168.1.100:5060 → 192.168.1.101:5060


t=20ms: DIALPLAN EXECUTES DIAL()
  Layer 5 (Dialplan):
    Executing [1000@from-internal:2] Dial(PJSIP/1000,20)

  Layer 4 (Config):
    Looks up endpoint "1000"
    Gets AOR: aor-1000
    Gets contact: sip:1000@192.168.1.102:5060

  Layer 3 (Asterisk):
    Creates outbound channel: PJSIP/1000-00000002


t=25ms: ASTERISK SENDS INVITE TO 1000
  Layer 2 (SIP):
    INVITE sip:1000@192.168.1.102:5060 SIP/2.0

  Layer 1 (Network):
    UDP packet 192.168.1.100:5060 → 192.168.1.102:5060


t=30ms: CLIENT 1000 SENDS 180 RINGING
  Layer 1 (Network):
    UDP packet 192.168.1.102:5060 → 192.168.1.100:5060

  Layer 2 (SIP):
    SIP/2.0 180 Ringing

  Layer 3 (Asterisk):
    Changes channel state: PJSIP/1000-00000002 → RINGING


t=35ms: ASTERISK FORWARDS RINGING TO 1001
  Layer 2 (SIP):
    SIP/2.0 180 Ringing

  Layer 1 (Network):
    UDP packet 192.168.1.100:5060 → 192.168.1.101:5060


t=3000ms: CLIENT 1000 ANSWERS
  Layer 1 (Network):
    UDP packet 192.168.1.102:5060 → 192.168.1.100:5060

  Layer 2 (SIP):
    SIP/2.0 200 OK
    Content-Type: application/sdp
    (SDP: media IP=192.168.1.102, port=10002, codec=ulaw)

  Layer 3 (Asterisk):
    Changes channel state: PJSIP/1000-00000002 → UP
    Extracts SDP: 192.168.1.102:10002, codec ulaw


t=3005ms: ASTERISK FORWARDS 200 OK TO 1001
  Layer 2 (SIP):
    SIP/2.0 200 OK
    (SDP: media IP=192.168.1.102, port=10002, codec=ulaw)

  Layer 1 (Network):
    UDP packet 192.168.1.100:5060 → 192.168.1.101:5060


t=3010ms: CLIENT 1001 SENDS ACK
  Layer 2 (SIP):
    ACK sip:1000@192.168.1.102:5060 SIP/2.0

  Layer 1 (Network):
    UDP packet 192.168.1.101:5060 → 192.168.1.102:5060


t=3015ms: MEDIA STARTS FLOWING
  Layer 5 (Media):
    RTP stream 1: 192.168.1.101:10000 ↔ 192.168.1.102:10002
    RTP stream 2: 192.168.1.102:10002 ↔ 192.168.1.101:10000
    Codec: ulaw (payload type 0)
    Rate: 50 packets/second each direction

  Layer 3 (Asterisk):
    Dial() is bridging channels
    Forwarding RTP packets between endpoints
    (Or: endpoints send RTP directly if direct media enabled)


t=10000ms: CLIENT 1001 HANGS UP
  Layer 2 (SIP):
    BYE sip:1000@192.168.1.102:5060 SIP/2.0

  Layer 1 (Network):
    UDP packet 192.168.1.101:5060 → 192.168.1.102:5060

  Layer 3 (Asterisk):
    Dial() returns
    Both channels marked for hangup


t=10005ms: ASTERISK SENDS BYE TO 1000
  Layer 2 (SIP):
    BYE sip:1000@192.168.1.102:5060 SIP/2.0

  Layer 1 (Network):
    UDP packet 192.168.1.100:5060 → 192.168.1.102:5060


t=10010ms: BOTH ENDPOINTS SEND 200 OK
  Layer 2 (SIP):
    SIP/2.0 200 OK (to BYE)

  Layer 3 (Asterisk):
    Destroys channels
    Frees memory
    Call complete


t=10015ms: DIALPLAN EXECUTION COMPLETES
  Layer 5 (Dialplan):
    Executing [1000@from-internal:3] Hangup()
    PBX thread terminates
```

### Configuration References During Call

**What config was used at each step:**

```
Incoming INVITE:
  → Uses: [1001] endpoint (pjsip.conf)
  → Gets: context=from-internal

Dialplan execution:
  → Uses: [from-internal] (extensions.conf)
  → Matches: exten => 1000,1,Answer()

Dial() application:
  → Uses: [1000] endpoint (pjsip.conf)
  → Gets: aors=aor-1000
  → Uses: [aor-1000] (pjsip.conf)
  → Gets: contact=sip:1000@192.168.1.102:5060

Codec negotiation:
  → Uses: [1001] allow=ulaw,alaw
  → Uses: [1000] allow=ulaw,alaw
  → Intersection: ulaw,alaw
  → Client chooses: ulaw
```

### How to See This Yourself

**Capture everything:**
```bash
# Terminal 1: Capture packets
$ sudo tcpdump -i any -n -s 0 'port 5060 or portrange 10000-20000' -w /tmp/call.pcap

# Terminal 2: Watch Asterisk processing
$ docker exec -it asterisk asterisk -rvvvvv

# Terminal 3: Make a call from SIP client

# Then analyze /tmp/call.pcap in Wireshark
```

**Watch specific layers:**
```bash
# Layer 1 (Network): See packet timing
$ sudo tcpdump -i any -n -tt 'port 5060'

# Layer 2 (SIP): See message content
$ sudo tcpdump -i any -n -A 'port 5060'

# Layer 3 (Asterisk): See internal processing
$ docker exec asterisk asterisk -rvvvvv

# Layer 5 (Media): See RTP statistics
$ docker exec asterisk asterisk -rx "rtp show stats"
```

---

# PART 3: HANDS-ON LEARNING - See It Yourself

## Section 8: Observation Tools

### tcpdump - See Network Packets

**Basic SIP capture:**
```bash
$ sudo tcpdump -i any -n 'port 5060'
```

**With packet content (ASCII):**
```bash
$ sudo tcpdump -i any -n -A 'port 5060'
# You'll see actual SIP messages in text
```

**Capture SIP + RTP:**
```bash
$ sudo tcpdump -i any -n 'port 5060 or portrange 10000-20000' -w /tmp/call.pcap
# Save to file for Wireshark analysis
```

**Filter by IP:**
```bash
$ sudo tcpdump -i any -n 'port 5060 and host 192.168.1.101'
# Only packets to/from specific client
```

### Asterisk CLI - See Internal State

**Connect to CLI:**
```bash
$ docker exec -it asterisk asterisk -rvvvvv
# -r = remote console
# -vvvvv = very verbose (5 levels)
```

**Show endpoints:**
```
asterisk*CLI> pjsip show endpoints
Endpoint:  1000/1000                                 Not in use    0 of inf
    Transport:  transport-udp

 Endpoint:  1001/1001                                Not in use    0 of inf
    Transport:  transport-udp
```

**Show active calls:**
```
asterisk*CLI> core show channels
Channel              Location             State   Application(Data)
PJSIP/1001-00000001  1000@from-internal:2 Up      Dial(PJSIP/1000,20)
PJSIP/1000-00000002  s@default:1          Up      AppDial(Outgoing Line)
2 active channels
```

**Show RTP statistics:**
```
asterisk*CLI> rtp show stats
SSRC           Lost   Jitter  RTT     Count
0x12345678     0      0.002   0.015   5000
```

**Watch dialplan execution:**
```
asterisk*CLI> core set verbose 5
# Then make a call, you'll see:
Executing [1000@from-internal:1] Answer("PJSIP/1001-00000001", "")
Executing [1000@from-internal:2] Dial("PJSIP/1001-00000001", "PJSIP/1000,20")
```

### netstat/ss - See Open Sockets

**See Asterisk's listening ports:**
```bash
$ docker exec asterisk netstat -ulnp | grep asterisk
udp  0.0.0.0:5060   0.0.0.0:*  1/asterisk
udp  0.0.0.0:10000  0.0.0.0:*  1/asterisk
udp  0.0.0.0:10001  0.0.0.0:*  1/asterisk
```

**Modern alternative (ss):**
```bash
$ docker exec asterisk ss -ulnp | grep asterisk
UNCONN  0  0  0.0.0.0:5060  0.0.0.0:*  users:(("asterisk",pid=1,fd=23))
```

### Docker Tools - See Container Networking

**See container IP:**
```bash
$ docker inspect asterisk | grep IPAddress
"IPAddress": "172.17.0.2"
```

**See port mappings:**
```bash
$ docker port asterisk
5060/udp -> 0.0.0.0:5060
10000/udp -> 0.0.0.0:10000
```

**See iptables rules Docker created:**
```bash
$ sudo iptables -t nat -L DOCKER -n
Chain DOCKER (target: DNAT)
DNAT  udp  --  0.0.0.0/0  0.0.0.0/0  dpt:5060 to:172.17.0.2:5060
```

---

## Section 9: Experiments to Deepen Understanding

### Experiment 1: Change SIP Port

**Goal:** Understand what `bind=0.0.0.0:5060` actually does

**Steps:**
1. Edit pjsip.conf:
   ```ini
   [transport-udp]
   type=transport
   protocol=udp
   bind=0.0.0.0:5061    # Changed from 5060 to 5061
   ```

2. Reload:
   ```bash
   $ docker restart asterisk  # Transport changes need full restart
   ```

3. Verify:
   ```bash
   $ docker exec asterisk netstat -ulnp | grep 5061
   udp  0.0.0.0:5061  0.0.0.0:*  1/asterisk
   ```

**Prediction:** 
- Asterisk now listens on 5061 instead of 5060
- SIP clients using port 5060 will fail
- Must reconfigure clients to use 5061

**Result:** Exactly as predicted! This proves the bind= parameter directly controls which socket is opened.

---

### Experiment 2: Remove a Codec

**Goal:** Understand codec negotiation

**Steps:**
1. Edit pjsip.conf for endpoint 1000:
   ```ini
   [1000]
   type=endpoint
   allow=!all,alaw    # Only alaw, removed ulaw
   ```

2. Keep endpoint 1001 with both:
   ```ini
   [1001]
   type=endpoint
   allow=!all,ulaw,alaw    # Both codecs
   ```

3. Reload:
   ```bash
   $ docker exec asterisk asterisk -rx "module reload res_pjsip"
   ```

**Prediction:**
- 1001 offers: ulaw, alaw
- 1000 only accepts: alaw
- Intersection: alaw only
- Call succeeds with alaw codec

**Verify:**
```bash
$ docker exec asterisk asterisk -rx "pjsip show endpoint 1000"
Codecs: (alaw)    # Only alaw now

# During call:
$ docker exec asterisk asterisk -rx "rtp show stats"
# Payload type should be 8 (alaw) not 0 (ulaw)
```

---

### Experiment 3: Break Priority Sequence

**Goal:** Understand dialplan priority requirements

**Steps:**
1. Edit extensions.conf:
   ```ini
   [from-internal]
   exten => 1000,1,Answer()
   exten => 1000,3,Dial(PJSIP/1000,20)    # Skipped priority 2!
   exten => 1000,4,Hangup()
   ```

2. Reload:
   ```bash
   $ docker exec asterisk asterisk -rx "dialplan reload"
   ```

**Prediction:**
- Priority 1 executes: Answer()
- Asterisk looks for priority 2: NOT FOUND
- Dialplan terminates (doesn't reach priority 3)
- Call connects but immediately hangs up

**Verify:**
```bash
$ docker exec asterisk asterisk -rvvvvv
# Make a call, watch output:
Executing [1000@from-internal:1] Answer()
# No priority 2 found, terminating
```

**What this proves:** Priorities must be sequential starting from 1, no gaps allowed!

---

## Section 10: Troubleshooting from First Principles

### Issue: "No ringing when I call extension 1000"

**Don't guess. Check each layer systematically:**

**Layer 1: Is the packet arriving at the host?**
```bash
$ sudo tcpdump -i any -n 'port 5060 and host 192.168.1.101'
# Make a call

# If NO packets: Network/firewall issue
# If YES packets: Continue to Layer 2
```

**Layer 2: Is Asterisk receiving the SIP INVITE?**
```bash
$ docker exec asterisk tcpdump -i eth0 -n port 5060
# Should see packet arrive at container

# If NO: Docker networking issue (check iptables)
# If YES: Continue to Layer 3
```

**Layer 3: Is endpoint recognized?**
```bash
$ docker exec asterisk asterisk -rvvvvv
# Watch for: "endpoint identified as 1001"

# If "endpoint not found": Check pjsip.conf [1001] exists
# If identified: Continue to Layer 4
```

**Layer 4: Is dialplan executing?**
```bash
# In CLI, look for:
Executing [1000@from-internal:1] Answer()

# If NOT executing:
#   - Check endpoint's context matches dialplan section
#   - Check extension 1000 exists in that context
```

**Layer 5: Is Dial() reaching endpoint 1000?**
```bash
# In CLI, look for:
Called PJSIP/1000

# If "no such endpoint":
#   - Check pjsip.conf [1000] exists
# If "Destination not available":
#   - Check AOR has valid contact
```

---

# PART 4: DEEP DIVES

I'll provide targeted deep dives for specific subsystems you're likely to explore.

## Section 11: Docker Networking Internals

**How packets actually route from host to container:**

**Step-by-step packet journey:**
```
1. SIP client sends to 192.168.1.100:5060 (host IP)
2. Packet arrives at host's eth0
3. iptables PREROUTING chain processes packet
4. DNAT rule: Destination 192.168.1.100:5060 → 172.17.0.2:5060
5. Routing decision: 172.17.0.2 is on docker0 bridge
6. Packet forwarded to docker0 interface
7. docker0 bridges to container's veth interface
8. Packet arrives at container's eth0
9. Asterisk's socket receives packet via recvfrom()
```

**See the iptables rules:**
```bash
$ sudo iptables -t nat -L -n -v
Chain PREROUTING
target     prot opt in     out     source      destination
DOCKER     all  --  *      *       0.0.0.0/0   0.0.0.0/0

Chain DOCKER
target     prot opt in     out     source      destination
DNAT       udp  --  !docker0 *     0.0.0.0/0   0.0.0.0/0  udp dpt:5060 to:172.17.0.2:5060
```

**Translation:** "If packet arrives on non-docker0 interface, destined for port 5060, change destination to 172.17.0.2:5060"

---

## Section 12: PJSIP vs Asterisk Architecture

**The layer stack:**

```
Application:   extensions.conf dialplan
                      ↓
Asterisk Core: Generic channel interface
                      ↓
Channel Driver: chan_pjsip.so (Asterisk module)
                      ↓ (translates)
PJSIP Library: libpjproject (C++ SIP stack)
                      ↓
OS:            UDP sockets, send()/recv()
```

**What each layer does:**

**Dialplan:** `Dial(PJSIP/1000)`
- "Call endpoint 1000 using PJSIP channel driver"

**Asterisk Core:** 
- Calls chan_pjsip functions: `pjsip_request_call()`

**chan_pjsip.so:**
- Translates Asterisk concepts → PJSIP concepts
- Looks up endpoint, AOR, creates PJSIP session

**PJSIP Library:**
- Constructs actual SIP INVITE message
- Manages SIP transaction state machine
- Handles retransmissions

**Network:**
- sendto() actually sends UDP packet

---

# PART 5: MASTERY

## Section 14: Mental Model - How It All Fits Together

**The complete system in one view:**

```
┌─────────────────────────────────────────────────────────────┐
│                    SIP CLIENT 1001                          │
│           IP: 192.168.1.101  Port: 5060                     │
└──────────────────────┬──────────────────────────────────────┘
                       │ SIP INVITE
                       │ (UDP, text protocol)
                       ↓
┌─────────────────────────────────────────────────────────────┐
│                   DOCKER HOST                                │
│  ┌────────────────────────────────────────────────────────┐ │
│  │  iptables: DNAT 192.168.1.100:5060 → 172.17.0.2:5060  │ │
│  └──────────────────────┬─────────────────────────────────┘ │
│                         ↓                                    │
│  ┌────────────────────────────────────────────────────────┐ │
│  │           ASTERISK CONTAINER                           │ │
│  │                                                        │ │
│  │  Process: /usr/sbin/asterisk (PID 1)                  │ │
│  │  ┌──────────────────────────────────────────────────┐ │ │
│  │  │ Socket: UDP 0.0.0.0:5060 (fd=23)                 │ │ │
│  │  │ epoll_wait() → packet arrives → recvfrom()       │ │ │
│  │  └──────────────────────────────────────────────────┘ │ │
│  │  ┌──────────────────────────────────────────────────┐ │ │
│  │  │ PJSIP Library: Parses SIP message                │ │ │
│  │  │ Identifies endpoint from pjsip.conf              │ │ │
│  │  └──────────────────────────────────────────────────┘ │ │
│  │  ┌──────────────────────────────────────────────────┐ │ │
│  │  │ PBX Engine: Executes extensions.conf             │ │ │
│  │  │ Answer() → Dial(PJSIP/1000) → Hangup()          │ │ │
│  │  └──────────────────────────────────────────────────┘ │ │
│  │                                                        │ │
│  └────────────────────────────────────────────────────────┘ │
└──────────────────────┬──────────────────────────────────────┘
                       │ SIP INVITE
                       ↓
┌─────────────────────────────────────────────────────────────┐
│                    SIP CLIENT 1000                          │
│           IP: 192.168.1.102  Port: 5060                     │
│           ← 200 OK (answered)                               │
└─────────────────────────────────────────────────────────────┘
                       ↕
                  RTP Media Flow
         192.168.1.101:10000 ↔ 192.168.1.102:10002
              (50 packets/sec, ulaw codec)
```

**Configuration → Runtime Mapping:**
```
pjsip.conf [transport-udp] → UDP socket on 0.0.0.0:5060
pjsip.conf [1001] → Endpoint object in memory (Sorcery)
pjsip.conf [aor-1001] → Contact location for routing
extensions.conf [from-internal] → Dialplan execution rules
```

---

## Section 15: Going Deeper

**Now that you understand the basics, explore:**

1. **SIP Authentication**
   - Digest challenge/response (not plaintext)
   - How REGISTER works with auth
   - Multiple auth attempts

2. **NAT Traversal**
   - Why `rport` in Via header matters
   - STUN/TURN/ICE protocols
   - How to make this work across internet

3. **SDP Negotiation**
   - How codecs are offered and chosen
   - Multiple media types (audio + video)
   - Session attributes

4. **RTP/RTCP**
   - RTCP companion protocol for statistics
   - How jitter buffers adapt
   - Packet loss handling

5. **Asterisk Modules**
   - Write your own dialplan application
   - Create custom channel driver
   - AGI (Asterisk Gateway Interface) for scripting

**Resources for deeper learning:**
- RFC 3261 (SIP) - The actual protocol specification
- RFC 3550 (RTP) - Real-time transport protocol
- Asterisk: The Definitive Guide (book)
- PJSIP documentation - Understanding the library

---

# Appendix: Quick Reference

## Common Commands

```bash
# Asterisk CLI
docker exec -it asterisk asterisk -rvvvvv

# Reload configs
asterisk -rx "dialplan reload"
asterisk -rx "module reload res_pjsip"

# Show status
asterisk -rx "pjsip show endpoints"
asterisk -rx "core show channels"
asterisk -rx "rtp show stats"

# Network capture
sudo tcpdump -i any -n 'port 5060'
sudo tcpdump -i any -n -A 'port 5060'  # With content

# Container networking
docker inspect asterisk | grep IPAddress
docker port asterisk
sudo iptables -t nat -L DOCKER -n
```

## File Locations

```
/etc/asterisk/pjsip.conf        - SIP endpoints, transports
/etc/asterisk/extensions.conf   - Dialplan (call routing)
/etc/asterisk/modules.conf      - Module loading
/var/log/asterisk/messages      - Asterisk logs
/usr/lib/asterisk/modules/      - Loadable modules (.so files)
```

---

**End of README**

This README is your guide to understanding telephony from the ground up. Use it as reference when building your project, and revisit sections as you experiment with the system. The goal is genuine understanding, not just configuration.
# simpy_v1
