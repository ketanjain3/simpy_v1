## Testing Guide - Making Your First Call

This guide walks you through testing your Asterisk PJSIP environment with real SIP clients.

---

## Prerequisites

Before testing, ensure:
- ✓ Asterisk container is running (`docker ps | grep asterisk`)
- ✓ All verification scripts pass (network, PJSIP, dialplan)
- ✓ You have two devices available for SIP clients
- ✓ IP addresses are configured in `asterisk/pjsip.conf`

---

## Recommended SIP Softphones

Choose based on your platform:

### Desktop Applications
- **Zoiper** (Windows, Mac, Linux) - User-friendly, free version available
  - Download: https://www.zoiper.com/
- **Linphone** (Windows, Mac, Linux) - Open source, feature-rich
  - Download: https://www.linphone.org/
- **MicroSIP** (Windows only) - Lightweight, portable
  - Download: https://www.microsip.org/

### Mobile Applications
- **Zoiper** (iOS, Android)
- **Linphone** (iOS, Android)
- **Grandstream Wave** (iOS, Android)

---

## Step 1: Determine Your Network Configuration

### Find Docker Host IP

This is the IP your SIP clients will connect to:

```bash
# On Linux/Mac
hostname -I | awk '{print $1}'

# Or
ip addr show | grep "inet " | grep -v "127.0.0.1"

# Example output: 192.168.1.100
```

### Find SIP Client IPs

On each device running a SIP client:

**Linux/Mac:**
```bash
hostname -I
# or
ifconfig | grep "inet "
```

**Windows:**
```cmd
ipconfig
```

**Example topology:**
- Docker Host: 192.168.1.100
- SIP Client 1 (extension 1000): 192.168.1.105
- SIP Client 2 (extension 1001): 192.168.1.106

### Update Configuration

Edit `asterisk/pjsip.conf` with your actual IPs:

```ini
[aor-1000]
contact=sip:1000@192.168.1.105:5060    # ← Your device IP

[aor-1001]
contact=sip:1001@192.168.1.106:5060    # ← Your device IP
```

After updating, reload PJSIP:
```bash
docker exec asterisk asterisk -rx "module reload res_pjsip"
```

---

## Step 2: Configure SIP Client - Extension 1000

### Basic Settings

| Setting | Value |
|---------|-------|
| **Account Name** | Extension 1000 |
| **Username** | 1000 |
| **Password** | secure1000pass |
| **Domain/Server** | 192.168.1.100 (your Docker host IP) |
| **Port** | 5060 |
| **Transport** | UDP |

### Advanced Settings (if available)

| Setting | Value | Notes |
|---------|-------|-------|
| **Proxy/Outbound Proxy** | (empty) | Not needed for local setup |
| **Registration** | Disable or ignore errors | Using static contacts |
| **STUN Server** | (empty) | Not needed for local network |
| **Codec Priority** | ulaw, alaw | Must match Asterisk config |
| **NAT Traversal** | Disable | On local network |

### Platform-Specific Guides

#### Zoiper Configuration

1. Open Zoiper → Settings → Accounts → Add Account
2. Select "SIP" as protocol
3. Enter credentials:
   - Username: `1000`
   - Password: `secure1000pass`
   - Domain: `192.168.1.100:5060`
4. Advanced settings:
   - Outbound proxy: (leave empty)
   - Transport: UDP
5. Save and wait for connection

**Note**: Zoiper may show "Registration Failed" - this is normal with static contacts. The client can still make calls.

#### Linphone Configuration

1. Open Linphone → Preferences → SIP Accounts → Add
2. Fill in:
   - Username: `1000`
   - Password: `secure1000pass`
   - Domain: `192.168.1.100`
   - Transport: UDP
3. Advanced:
   - Disable "Register"
   - Port: 5060
4. Apply settings

#### MicroSIP Configuration (Windows)

1. Menu → Add Account
2. Enter details:
   - Account name: Extension 1000
   - SIP Server: `192.168.1.100`
   - SIP Proxy: (empty)
   - Username: `1000`
   - Password: `secure1000pass`
3. Advanced:
   - Port: 5060
   - Transport: UDP
4. Save

---

## Step 3: Configure SIP Client - Extension 1001

Use the same process as Extension 1000, but with:
- **Username**: 1001
- **Password**: secure1001pass
- Same Docker host IP and port

---

## Step 4: Prepare for Testing

Before making the first call, set up monitoring tools.

### Terminal 1: Asterisk CLI (Watch Call Processing)

```bash
docker exec -it asterisk asterisk -rvvvvv
```

You'll see a CLI prompt:
```
Asterisk 20.10.0, Copyright (C) 1999 - 2023, Sangoma Technologies Corporation
*CLI>
```

Keep this open to watch real-time call processing.

### Terminal 2: Packet Capture (Watch Network Traffic)

```bash
sudo tcpdump -i any -n 'port 5060 or portrange 10000-20000' -w /tmp/call.pcap
```

This captures:
- SIP messages (port 5060)
- RTP media packets (ports 10000-20000)

Press Ctrl+C to stop capturing when done.

### Terminal 3: Container Logs (Watch System Messages)

```bash
docker compose logs -f
```

---

## Step 5: Make Your First Test Call

### The Test Procedure

1. **From Extension 1001**: Dial `1000`
2. **On Extension 1000**: Phone should ring - Answer the call
3. **Speak into microphone** on both ends
4. **Verify audio** flows both directions
5. **Hang up** from either end

### Expected Behavior Timeline

**When 1001 dials 1000:**

1. **1001 hears**: "Calling..." or ringing tone
2. **1000 hears**: Phone rings
3. **After answer**: Both hear each other
4. **After hangup**: Call ends cleanly

---

## Step 6: Observe the Call Flow

### In Asterisk CLI (Terminal 1)

You should see output like this:

```
-- PJSIP/1001-00000001 is calling 1000
    [Channel created for incoming call from 1001]

-- Executing [1000@from-internal:1] NoOp("PJSIP/1001-00000001", "Call from 1001 to 1000") in new stack
    [Dialplan priority 1: NoOp logging]

-- Executing [1000@from-internal:2] Answer("PJSIP/1001-00000001", "") in new stack
    [Dialplan priority 2: Answer the call - sends 200 OK to 1001]

-- Executing [1000@from-internal:3] Dial("PJSIP/1001-00000001", "PJSIP/1000,20") in new stack
    [Dialplan priority 3: Dial extension 1000]

-- Called PJSIP/1000
    [Asterisk sends INVITE to 1000's contact address]

-- PJSIP/1000-00000002 is ringing
    [1000's phone is ringing - received 180 Ringing]

-- PJSIP/1000-00000002 answered PJSIP/1001-00000001
    [1000 answered - received 200 OK]

-- Channel PJSIP/1001-00000001 joined 'simple_bridge' basic-bridge <uuid>
-- Channel PJSIP/1000-00000002 joined 'simple_bridge' basic-bridge <uuid>
    [Two channels bridged - RTP flows between them]

[... call in progress ...]

-- Channel PJSIP/1000-00000002 left 'simple_bridge' basic-bridge <uuid>
-- Channel PJSIP/1001-00000001 left 'simple_bridge' basic-bridge <uuid>
    [One party hung up - channels leave bridge]

-- Executing [1000@from-internal:4] NoOp("PJSIP/1001-00000001", "Dial completed with status: ANSWER") in new stack
    [Dialplan priority 4: Log the result]

-- Executing [1000@from-internal:5] Hangup("PJSIP/1001-00000001", "") in new stack
    [Dialplan priority 5: Clean hangup]
```

### Key Observations

- **Channel naming**: `PJSIP/1001-00000001` (endpoint-unique_id)
- **Dialplan execution**: Sequential priorities 1→2→3→4→5
- **Bridge creation**: Connects the two channels for media
- **DIALSTATUS**: Should show "ANSWER" for successful calls

---

## Step 7: Analyze Packet Capture

### Stop the Capture

In Terminal 2, press `Ctrl+C` to stop tcpdump.

### View SIP Messages (Text-based Protocol)

```bash
sudo tcpdump -r /tmp/call.pcap -n -A 'port 5060' | less
```

Look for these SIP messages in sequence:

#### 1. INVITE (1001 → Asterisk)
```
INVITE sip:1000@192.168.1.100 SIP/2.0
Via: SIP/2.0/UDP 192.168.1.106:5060
From: "1001" <sip:1001@192.168.1.100>
To: <sip:1000@192.168.1.100>
Call-ID: abc123...
CSeq: 1 INVITE
Contact: <sip:1001@192.168.1.106:5060>
Content-Type: application/sdp

v=0
o=- 123456 123456 IN IP4 192.168.1.106
s=-
c=IN IP4 192.168.1.106
t=0 0
m=audio 10000 RTP/AVP 0 8
a=rtpmap:0 PCMU/8000
a=rtpmap:8 PCMA/8000
```

**Explanation**:
- **INVITE**: Requests to establish a call to 1000
- **Via**: Shows where responses should go
- **SDP body**: Describes media (audio, codecs, RTP port)
- **m=audio 10000**: RTP will be on port 10000
- **rtpmap**: Codec 0 = ulaw (PCMU), codec 8 = alaw (PCMA)

#### 2. 100 Trying (Asterisk → 1001)
```
SIP/2.0 100 Trying
Via: SIP/2.0/UDP 192.168.1.106:5060
From: "1001" <sip:1001@192.168.1.100>
To: <sip:1000@192.168.1.100>
Call-ID: abc123...
CSeq: 1 INVITE
```

**Explanation**: Asterisk acknowledges receipt of INVITE

#### 3. INVITE (Asterisk → 1000)
```
INVITE sip:1000@192.168.1.105:5060 SIP/2.0
[Similar structure to first INVITE]
```

**Explanation**: Asterisk forwards the call to 1000

#### 4. 180 Ringing (1000 → Asterisk → 1001)
```
SIP/2.0 180 Ringing
```

**Explanation**: 1000's phone is ringing

#### 5. 200 OK (1000 → Asterisk → 1001)
```
SIP/2.0 200 OK
Contact: <sip:1000@192.168.1.105:5060>
Content-Type: application/sdp

v=0
o=- 789012 789012 IN IP4 192.168.1.105
s=-
c=IN IP4 192.168.1.105
t=0 0
m=audio 10002 RTP/AVP 0
a=rtpmap:0 PCMU/8000
```

**Explanation**:
- Call is answered
- 1000 will send/receive RTP on port 10002
- Negotiated codec: ulaw (PCMU)

#### 6. ACK (1001 → Asterisk → 1000)
```
ACK sip:1000@192.168.1.105:5060 SIP/2.0
```

**Explanation**: Confirms receipt of 200 OK, call is established

#### 7. RTP Packets (During Call)
View with Wireshark for best analysis, or:
```bash
sudo tcpdump -r /tmp/call.pcap -n 'udp and portrange 10000-20000' | head -20
```

**Characteristics**:
- UDP packets
- 50 packets/second (20ms intervals)
- ~200 bytes per packet
- Bidirectional flow

#### 8. BYE (Either Party → Other)
```
BYE sip:1001@192.168.1.106:5060 SIP/2.0
```

**Explanation**: Hangup request

#### 9. 200 OK (Response to BYE)
```
SIP/2.0 200 OK
```

**Explanation**: Hangup acknowledged, call ends

### Analyze with Wireshark (Recommended)

```bash
wireshark /tmp/call.pcap &
```

In Wireshark:
1. **Filter for SIP**: Enter `sip` in filter box
2. **View call flow**: Telephony → VoIP Calls → Select call → Flow Sequence
3. **Analyze RTP**: Telephony → RTP → RTP Streams
4. **Listen to audio**: Select RTP stream → Analyze → Play Streams

---

## Step 8: Check RTP Statistics

During an active call, check RTP statistics:

```bash
docker exec asterisk asterisk -rx "rtp show stats"
```

**Example output:**
```
Channel: PJSIP/1001-00000001
  SSRC: 12345678
  Codec: ulaw (PCMU)
  Packets sent: 1250
  Packets received: 1248
  Packets lost: 0 (0.0%)
  Jitter: 0.5 ms
  Remote address: 192.168.1.106:10000
```

**Good indicators:**
- Packet loss: < 1%
- Jitter: < 20ms
- Packets flowing in both directions

---

## Troubleshooting Common Issues

### Issue 1: SIP Client Shows "Registration Failed"

**This is normal!** We're using static contacts, not dynamic registration.

**Fix**: Ignore registration errors. The client can still make calls.

**Why**: The config in `pjsip.conf` has static `contact=` addresses, so REGISTER is not needed.

### Issue 2: Call Connects But No Audio

**Causes**:
1. Firewall blocking RTP ports (10000-20000)
2. Codec mismatch
3. Incorrect IP addresses

**Diagnosis**:
```bash
# Check RTP statistics during call
docker exec asterisk asterisk -rx "rtp show stats"

# Verify codecs match
docker exec asterisk asterisk -rx "pjsip show endpoint 1000"
docker exec asterisk asterisk -rx "pjsip show endpoint 1001"
```

**Fix**:
```bash
# Allow RTP ports (if using firewall)
sudo ufw allow 10000:20000/udp

# Or temporarily disable firewall for testing
sudo ufw disable
```

### Issue 3: Call Doesn't Ring on 1000

**Diagnosis**:
```bash
# Verify AOR contact address
docker exec asterisk asterisk -rx "pjsip show aor aor-1000"

# Check if IP is correct
ping 192.168.1.105  # (your 1000 client IP)
```

**Fix**:
1. Update `contact=` in `asterisk/pjsip.conf` with correct IP
2. Reload: `docker exec asterisk asterisk -rx "module reload res_pjsip"`
3. Ensure SIP client is actually running and listening

### Issue 4: "404 Not Found" or "480 Temporarily Unavailable"

**Cause**: Endpoint not recognized or not reachable

**Diagnosis**:
```bash
# Check endpoint exists
docker exec asterisk asterisk -rx "pjsip show endpoint 1000"

# Check AOR has contact
docker exec asterisk asterisk -rx "pjsip show aor aor-1000"

# Test network connectivity
ping <client_ip>
```

**Fix**: Verify configuration and IP addresses are correct.

### Issue 5: Asterisk CLI Shows No Activity

**Cause**: SIP messages not reaching Asterisk

**Diagnosis**:
```bash
# Check if packets reach host
sudo tcpdump -i any -n port 5060

# Check if container is listening
docker exec asterisk netstat -ulnp | grep 5060

# Check port mapping
docker port asterisk 5060/udp
```

**Fix**:
```bash
# Restart container
docker compose restart

# Check firewall
sudo ufw allow 5060/udp
```

---

## Advanced Testing Scenarios

### Test 1: Multiple Concurrent Calls

If you have 4 endpoints configured:

```bash
# 1001 calls 1000
# 1003 calls 1002 (simultaneously)
```

Watch channel count:
```bash
docker exec asterisk asterisk -rx "core show channels"
```

### Test 2: Call Busy Scenario

1. Establish call: 1001 → 1000
2. While call is active, dial 1000 from another extension
3. Should receive busy signal

### Test 3: Call to Non-Existent Extension

From 1001, dial 9999:
- Should execute invalid extension handler
- Watch Asterisk CLI for "i" extension execution

### Test 4: Codec Negotiation

Edit `asterisk/pjsip.conf`:
```ini
[1000]
allow=!all,ulaw    # Only ulaw

[1001]
allow=!all,alaw    # Only alaw (no common codec!)
```

Reload and test:
```bash
docker exec asterisk asterisk -rx "module reload res_pjsip"
```

**Expected**: Call should fail with "488 Not Acceptable Here" (no common codec)

---

## Performance Testing

### Test Voice Quality

1. Make a call
2. Speak clearly into microphone
3. Listen on other end

**Issues to watch for**:
- Echo (should not occur with headsets)
- Choppy audio (packet loss)
- Delay/latency (> 150ms noticeable)

### Measure Latency

```bash
# During active call
docker exec asterisk asterisk -rx "rtp show stats"
```

Look at jitter values:
- < 20ms: Excellent
- 20-50ms: Good
- 50-100ms: Acceptable
- \> 100ms: Poor (investigate)

### Bandwidth Usage

```bash
# Monitor network traffic during call
sudo iftop -i any -f "port 10000 or portrange 10000-20000"
```

**Expected**: ~80 kbit/s per call (40 kbit/s each direction)

---

## Learning Experiments

After successful basic testing, try these experiments from the README:

1. **Experiment 1**: Change SIP port from 5060 to 5062
2. **Experiment 2**: Modify codec negotiation
3. **Experiment 3**: Introduce dialplan priority gaps

Each experiment helps understand how the system works at a deeper level.

---

## Verification Checklist

Use this after each test call:

- [ ] Call connected successfully
- [ ] Audio flows both directions
- [ ] No packet loss in RTP stats
- [ ] SIP messages visible in tcpdump
- [ ] Asterisk CLI shows proper call flow
- [ ] Hangup works cleanly from both ends
- [ ] No errors in container logs

---

## Next Steps

Once basic calling works:

1. **Study packet captures** - Understand every SIP header
2. **Trace call through all layers** - Network → Docker → PJSIP → Dialplan → RTP
3. **Try experiments** - Modify configuration and predict outcomes
4. **Add more endpoints** - Scale to 4+ extensions
5. **Implement features** - Voicemail, call forwarding, music on hold

Remember: The goal is deep understanding, not just "it works"!
