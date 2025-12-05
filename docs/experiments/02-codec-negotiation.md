# Experiment 2: Codec Negotiation

## Learning Objective

Understand how codec negotiation works in SIP calls and what happens when endpoints have incompatible codecs. This experiment demonstrates:
- How SDP (Session Description Protocol) advertises codec capabilities
- The intersection algorithm for codec selection
- What "488 Not Acceptable Here" means
- How to analyze codec negotiation in packet captures

## Prerequisites

- Completed basic setup
- Successfully made test calls
- Understand how to capture and read SIP messages

## Background Theory

### What Are Codecs?

**Codec** = Coder-Decoder - algorithms that compress/decompress audio

Common codecs in this project:
- **ulaw (G.711μ)**: 64 kbit/s, North America standard
- **alaw (G.711A)**: 64 kbit/s, International standard

### Codec Configuration in PJSIP

```ini
[endpoint]
allow=!all,ulaw,alaw
```

**Syntax breakdown:**
- `!all` = Deny all codecs first (clear the list)
- `ulaw` = Allow G.711 mu-law (codec ID 0)
- `alaw` = Allow G.711 A-law (codec ID 8)

**Order matters:** First allowed codec is preferred

### SDP Codec Advertisement

When a SIP client initiates a call, it includes SDP in the INVITE:

```
INVITE sip:1000@server SIP/2.0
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

**Key lines:**
- `m=audio ... 0 8` = Offers codec IDs 0 and 8
- `a=rtpmap:0 PCMU/8000` = ID 0 = ulaw at 8kHz
- `a=rtpmap:8 PCMA/8000` = ID 8 = alaw at 8kHz

### Codec Negotiation Flow

1. **Caller (1001) INVITE** → Offers: [ulaw, alaw]
2. **Asterisk checks** endpoint 1001's `allow=` setting
3. **Asterisk forwards INVITE** to 1000
4. **Callee (1000)** checks its allowed codecs
5. **Intersection** = codecs supported by all parties
6. **If intersection is empty** → 488 Not Acceptable Here
7. **If intersection exists** → Pick first common codec
8. **Callee (1000) 200 OK** → Confirms chosen codec

---

## Part A: Compatible Codecs (Baseline)

### Current Configuration

Check current codec settings:

```bash
docker exec asterisk asterisk -rx "pjsip show endpoint 1000"
docker exec asterisk asterisk -rx "pjsip show endpoint 1001"
```

Look for the `Allow:` line - should show:
```
Allow: (ulaw|alaw)
```

### Make a Test Call

1. **Start packet capture**:
   ```bash
   sudo tcpdump -i any -n -A 'port 5060' -w /tmp/codec-test.pcap
   ```

2. **Make call**: 1001 → 1000

3. **Stop capture** after call completes

### Analyze SDP in INVITE

```bash
sudo tcpdump -r /tmp/codec-test.pcap -n -A 'port 5060' | less
```

Find the INVITE message, look for:

```
m=audio 10000 RTP/AVP 0 8
a=rtpmap:0 PCMU/8000
a=rtpmap:8 PCMA/8000
```

**Question**: Which codecs did the caller offer?
```
[ Your answer: ]
```

### Analyze SDP in 200 OK

Find the 200 OK response, look for:

```
m=audio 10002 RTP/AVP 0
a=rtpmap:0 PCMU/8000
```

**Question**: Which codec was selected?
```
[ Your answer: ]
```

**Why this one?**:
```
[ Your explanation: ]
```

<details>
<summary>Show Explanation</summary>

**Selected codec**: ulaw (PCMU)

**Why**:
- Caller offered: [ulaw, alaw]
- Callee allowed: [ulaw, alaw]
- Intersection: [ulaw, alaw]
- **First in list wins**: ulaw is listed first

</details>

### Verify in RTP Statistics

During the call:

```bash
docker exec asterisk asterisk -rx "rtp show stats"
```

Look for:
```
Codec: ulaw (PCMU)
```

✓ Confirms codec negotiation result

---

## Part B: Restrict to Single Codec (Compatible)

### Prediction

**Scenario**:
- Endpoint 1000: Only ulaw
- Endpoint 1001: Only ulaw
- Asterisk: Allows both ulaw and alaw

**Your Prediction**: Will the call succeed? Which codec will be used?
```
[ Write prediction here ]
```

### Procedure

1. **Edit `asterisk/pjsip.conf`**:
   ```ini
   [1000]
   type=endpoint
   ; ... other settings ...
   allow=!all,ulaw        # Only ulaw, removed alaw

   [1001]
   type=endpoint
   ; ... other settings ...
   allow=!all,ulaw        # Only ulaw, removed alaw
   ```

2. **Reload PJSIP** (no restart needed):
   ```bash
   docker exec asterisk asterisk -rx "module reload res_pjsip"
   ```

3. **Verify changes**:
   ```bash
   docker exec asterisk asterisk -rx "pjsip show endpoint 1000" | grep "Allow:"
   docker exec asterisk asterisk -rx "pjsip show endpoint 1001" | grep "Allow:"
   ```

   **Expected output**:
   ```
   Allow: (ulaw)
   ```

4. **Start packet capture**:
   ```bash
   sudo tcpdump -i any -n -A 'port 5060' -w /tmp/codec-ulaw-only.pcap
   ```

5. **Make test call**: 1001 → 1000

6. **Observe in Asterisk CLI**:
   ```bash
   docker exec -it asterisk asterisk -rvvvvv
   ```

### Expected Behavior

**Call should succeed!**

**Codec negotiation**:
- 1001 offers: [ulaw]
- 1000 allows: [ulaw]
- Intersection: [ulaw] ✓
- Selected: ulaw

### Analyze Capture

```bash
sudo tcpdump -r /tmp/codec-ulaw-only.pcap -n -A 'port 5060'
```

**In INVITE**:
```
m=audio 10000 RTP/AVP 0
a=rtpmap:0 PCMU/8000
```

**In 200 OK**:
```
m=audio 10002 RTP/AVP 0
a=rtpmap:0 PCMU/8000
```

✓ Both parties agree on ulaw

---

## Part C: Incompatible Codecs (Failure Scenario)

### Prediction

**Scenario**:
- Endpoint 1000: Only ulaw
- Endpoint 1001: Only alaw
- **No common codec!**

**Your Prediction**: What will happen?
```
[ Write prediction here ]
```

<details>
<summary>Show Expected Outcome</summary>

**Expected**: Call will FAIL with SIP response "488 Not Acceptable Here"

**Reason**: Intersection of codecs is empty - no way to communicate

</details>

### Procedure

1. **Edit `asterisk/pjsip.conf`**:
   ```ini
   [1000]
   allow=!all,ulaw        # Only ulaw

   [1001]
   allow=!all,alaw        # Only alaw (incompatible!)
   ```

2. **Reload PJSIP**:
   ```bash
   docker exec asterisk asterisk -rx "module reload res_pjsip"
   ```

3. **Verify configuration**:
   ```bash
   docker exec asterisk asterisk -rx "pjsip show endpoint 1000" | grep "Allow:"
   # Expected: Allow: (ulaw)

   docker exec asterisk asterisk -rx "pjsip show endpoint 1001" | grep "Allow:"
   # Expected: Allow: (alaw)
   ```

4. **Watch Asterisk CLI**:
   ```bash
   docker exec -it asterisk asterisk -rvvvvv
   ```

5. **Start packet capture**:
   ```bash
   sudo tcpdump -i any -n -A 'port 5060' -w /tmp/codec-mismatch.pcap
   ```

6. **Attempt call**: 1001 → 1000

### Expected Behavior

**In Asterisk CLI**, you should see:

```
-- PJSIP/1001-00000001 is calling 1000
-- Executing [1000@from-internal:1] Answer() ...
-- Executing [1000@from-internal:2] Dial(PJSIP/1001-00000001, "PJSIP/1000,20") ...
-- Called PJSIP/1000
[WARNING] res_pjsip_session.c: Unsupported media type or format
-- Everyone is busy/congested at this time
-- DIALSTATUS: CHANUNAVAIL or CONGESTION
```

**On SIP client 1001**:
- May hear fast busy signal
- Or "Call failed" message

### Analyze Packet Capture

```bash
sudo tcpdump -r /tmp/codec-mismatch.pcap -n -A 'port 5060' | less
```

**Look for the failure response**:

1. **INVITE from 1001** (offers alaw):
   ```
   INVITE sip:1000@server SIP/2.0
   ...
   m=audio 10000 RTP/AVP 8
   a=rtpmap:8 PCMA/8000
   ```

2. **Asterisk forwards to 1000**:
   ```
   INVITE sip:1000@contact SIP/2.0
   ...
   m=audio 10000 RTP/AVP 8
   a=rtpmap:8 PCMA/8000
   ```

3. **1000 responds with 488**:
   ```
   SIP/2.0 488 Not Acceptable Here
   Via: ...
   From: ...
   To: ...
   Call-ID: ...
   Warning: 304 asterisk "Incompatible media format"
   ```

### Understanding the Failure

**Codec intersection algorithm**:

```
Caller (1001) offers:  [alaw]
Callee (1000) allows:  [ulaw]
Intersection:          [ ] (empty!)
Result:                488 Not Acceptable Here
```

**Why 488?**
- SIP response code 488 = "Not Acceptable Here"
- Means: "I cannot handle the media formats you proposed"
- RTP cannot flow without a common codec

---

## Part D: One-Way Compatibility (Asymmetric)

### Scenario

- Endpoint 1000: Allows [ulaw, alaw] (flexible)
- Endpoint 1001: Only allows [ulaw] (restricted)

### Prediction

**Test 1**: 1001 calls 1000
- 1001 offers: [ulaw]
- 1000 accepts: [ulaw] ✓

**Test 2**: 1000 calls 1001
- 1000 offers: [ulaw, alaw]
- 1001 can accept: [ulaw] ✓

**Your Prediction**: Will both directions work?
```
[ Write prediction here ]
```

### Procedure

1. **Configure**:
   ```ini
   [1000]
   allow=!all,ulaw,alaw   # Flexible

   [1001]
   allow=!all,ulaw        # Restricted
   ```

2. **Reload**:
   ```bash
   docker exec asterisk asterisk -rx "module reload res_pjsip"
   ```

3. **Test both directions**:
   - Call A: 1001 → 1000 (restricted → flexible)
   - Call B: 1000 → 1001 (flexible → restricted)

### Expected Results

**Both calls should succeed!**

**Call A** (1001 → 1000):
- 1001 offers: [ulaw]
- 1000 accepts: [ulaw]
- Selected: ulaw ✓

**Call B** (1000 → 1001):
- 1000 offers: [ulaw, alaw]
- 1001 accepts: [ulaw] (ignores alaw)
- Selected: ulaw ✓

**Key insight**: Only ONE common codec needed, doesn't matter which side is restrictive

---

## Part E: Codec Preference Order

### Background

When multiple codecs are compatible, **order matters**:

```ini
allow=!all,ulaw,alaw    # Prefers ulaw
allow=!all,alaw,ulaw    # Prefers alaw
```

### Experiment

1. **Configure different preferences**:
   ```ini
   [1000]
   allow=!all,ulaw,alaw   # Prefers ulaw

   [1001]
   allow=!all,alaw,ulaw   # Prefers alaw
   ```

2. **Reload and test**:
   ```bash
   docker exec asterisk asterisk -rx "module reload res_pjsip"
   ```

3. **Make call**: 1001 → 1000

4. **Check RTP statistics during call**:
   ```bash
   docker exec asterisk asterisk -rx "rtp show stats"
   ```

### Expected Result

**Selected codec**: alaw (caller's preference wins)

**Why?**
- Caller (1001) offers in order: [alaw, ulaw]
- Callee (1000) allows: [ulaw, alaw]
- Intersection: [alaw, ulaw]
- **First in caller's list**: alaw ✓

**Rule**: Caller's preference order takes priority

---

## Part F: Restore Default Configuration

After experiments, restore both endpoints to allow both codecs:

1. **Edit `asterisk/pjsip.conf`**:
   ```ini
   [1000]
   allow=!all,ulaw,alaw

   [1001]
   allow=!all,ulaw,alaw
   ```

2. **Reload**:
   ```bash
   docker exec asterisk asterisk -rx "module reload res_pjsip"
   ```

3. **Verify**:
   ```bash
   docker exec asterisk asterisk -rx "pjsip show endpoints" | grep "1000\|1001\|Allow"
   ```

4. **Test call** to confirm restoration

---

## Summary and Key Learnings

### Codec Negotiation Algorithm

```
1. Caller sends INVITE with SDP listing allowed codecs
2. Asterisk checks caller's endpoint configuration
3. Asterisk forwards INVITE to callee
4. Callee checks its endpoint configuration
5. Calculate intersection: caller ∩ callee
6. If intersection empty → 488 Not Acceptable Here
7. If intersection exists → Select first codec in caller's list
8. Callee sends 200 OK with selected codec
9. RTP flows using negotiated codec
```

### Key Concepts

1. **Intersection Required**:
   - At least ONE common codec between all parties
   - Empty intersection = call failure

2. **Preference Order**:
   - Order in `allow=` list matters
   - Caller's preference wins
   - First match in intersection selected

3. **SDP Advertisement**:
   - `m=audio` line lists codec IDs
   - `a=rtpmap` maps IDs to names
   - 200 OK contains single selected codec

4. **Configuration Flexibility**:
   - More codecs = more compatible
   - Fewer codecs = less bandwidth/CPU options
   - Trade-off: compatibility vs. control

### Common Issues

**Issue**: "488 Not Acceptable Here"
- **Cause**: No common codec
- **Fix**: Add common codec to both endpoints

**Issue**: Unexpected codec selected
- **Cause**: Preference order
- **Fix**: Reorder `allow=` list

**Issue**: Poor audio quality
- **Cause**: Low-quality codec negotiated
- **Fix**: Restrict to high-quality codecs only

### Verification Commands

```bash
# Check endpoint codec configuration
docker exec asterisk asterisk -rx "pjsip show endpoint 1000" | grep "Allow:"

# Check active codec during call
docker exec asterisk asterisk -rx "rtp show stats"

# View codec negotiation in SDP
sudo tcpdump -r capture.pcap -n -A 'port 5060' | grep -A5 "m=audio"
```

### Real-World Applications

1. **Bandwidth Management**:
   - Restrict to low-bitrate codecs on limited connections
   - Example: `allow=!all,g729` (8 kbit/s)

2. **Quality Optimization**:
   - Prefer high-quality codecs
   - Example: `allow=!all,opus,g722,ulaw`

3. **Compatibility**:
   - Support multiple codecs for diverse clients
   - Example: `allow=!all,opus,ulaw,alaw,gsm`

4. **Troubleshooting**:
   - Narrow to single codec to isolate issues
   - Example: `allow=!all,ulaw` (test only)

---

## Advanced Exercises

1. **Three-way incompatibility**:
   - Configure 3 endpoints with different codecs
   - Test: Can 1001 call 1000? Can 1002 call 1001?

2. **Codec bandwidth calculation**:
   - Measure actual bandwidth with `iftop` during calls
   - Compare ulaw vs. alaw (should be same: 64 kbit/s)

3. **Add new codec** (optional):
   - Install codec_gsm.so
   - Configure: `allow=!all,gsm` (13 kbit/s)
   - Compare audio quality

---

## Next Experiment

**Experiment 3**: Dialplan Priority Gaps - What happens when priorities aren't sequential?

---

## References

- README.md Section 5: PJSIP Codec Configuration
- README.md Section 7: Call Flow and Media Negotiation
- RFC 3261: SIP Protocol Specification
- RFC 4566: SDP (Session Description Protocol)
- RFC 3551: RTP Audio/Video Profile (Codec IDs)
