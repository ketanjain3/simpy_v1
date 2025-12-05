# SIP Client Configuration Examples

This directory contains configuration examples for popular SIP softphones to connect to your Asterisk PJSIP learning environment.

## Quick Start

**Before configuring any client**, determine your network setup:

1. **Docker Host IP** (where Asterisk is running):
   ```bash
   hostname -I | awk '{print $1}'
   ```
   Example: `192.168.1.100`

2. **Update pjsip.conf** with your device IPs:
   - Find your device's IP address
   - Edit `asterisk/pjsip.conf`
   - Update the `contact=` lines for aor-1000 and aor-1001
   - Reload: `docker exec asterisk asterisk -rx "module reload res_pjsip"`

---

## Universal Settings

These settings apply to ALL SIP clients:

| Setting | Extension 1000 | Extension 1001 |
|---------|----------------|----------------|
| **Username** | 1000 | 1001 |
| **Password** | secure1000pass | secure1001pass |
| **Domain/Server** | [Your Docker host IP] | [Your Docker host IP] |
| **Port** | 5060 | 5060 |
| **Transport** | UDP | UDP |
| **Registration** | Optional (will fail, but that's OK) | Optional (will fail, but that's OK) |

**Important**: We're using **static contacts**, so registration failures are normal. Your client can still make calls!

---

## Platform-Specific Guides

- [Zoiper (Desktop & Mobile)](#zoiper)
- [Linphone (Desktop & Mobile)](#linphone)
- [MicroSIP (Windows)](#microsip)
- [Bria (iOS & Android)](#bria)

---

## Zoiper

**Platforms**: Windows, Mac, Linux, iOS, Android
**Download**: https://www.zoiper.com/

### Configuration Steps

1. **Open Zoiper** → Settings → Accounts
2. Click **"Create Account"** or **"Add Account"**
3. Select **"SIP"** as protocol
4. Fill in details:

   **For Extension 1000**:
   ```
   Account name: Extension 1000
   Domain:       192.168.1.100:5060  (your Docker host IP)
   Username:     1000
   Password:     secure1000pass
   ```

5. Click **"Advanced"** or **"Show Advanced Settings"**:
   ```
   Outbound proxy:        (leave empty)
   Transport:             UDP
   STUN:                  (disable or leave empty)
   Use rport:             Yes
   Register on start:     No (or ignore registration errors)
   ```

6. **Audio Codecs** (if configurable):
   - Enable: PCMU (ulaw), PCMA (alaw)
   - Disable others for simplicity

7. Click **"Create"** or **"Save"**

### Expected Behavior

- **Status may show**: "Registration Failed" or "Not Registered"
- **This is normal!** Static contacts don't require registration
- **You can still**: Make and receive calls

### Making a Call

- Enter extension number: `1000` or `1001`
- Click dial button
- Should connect without registration

### Troubleshooting

**Issue**: "Service Unavailable"
- Check Docker host IP is correct
- Verify port 5060 is not blocked by firewall
- Test: `ping [docker_host_ip]`

**Issue**: "No Audio"
- Check firewall allows UDP 10000-20000
- Verify codecs: Settings → Audio → Codecs (enable PCMU/PCMA)

---

## Linphone

**Platforms**: Windows, Mac, Linux, iOS, Android
**Download**: https://www.linphone.org/

### Configuration Steps (Desktop)

1. **Open Linphone** → Preferences → SIP Accounts
2. Click **"Add"** or **"+"**
3. Select **"Use SIP address"**
4. Fill in:

   **For Extension 1000**:
   ```
   Username:     1000
   SIP Domain:   192.168.1.100  (your Docker host IP)
   Password:     secure1000pass
   Transport:    UDP
   ```

5. Click **"Advanced Settings"**:
   ```
   Outbound proxy:    (leave empty)
   Port:              5060
   Register:          Unchecked
   ```

6. **Codecs** (Audio → Codecs):
   - Enable: PCMU (G.711 μ-law), PCMA (G.711 A-law)
   - Move to top of list for priority

7. Click **"Apply"** or **"OK"**

### Configuration Steps (Mobile)

1. **Open Linphone** → Settings (gear icon) → Accounts
2. Tap **"+"** to add account
3. Select **"Use SIP account"**
4. Fill in:

   ```
   Username:     1000
   Password:     secure1000pass
   Domain:       192.168.1.100
   Transport:    UDP
   ```

5. **Advanced** (if available):
   - Disable registration
   - Port: 5060

### Making a Call

- On dialer, enter: `1000` or `1001`
- Press call button
- Should connect and show "In call"

### Troubleshooting

**Issue**: Can't make calls
- Ensure you're on the same network as Docker host
- Check: Settings → Network → Wi-Fi (not cellular data)

**Issue**: "Forbidden" error
- Password may be incorrect
- Check `asterisk/pjsip.conf` for correct password

---

## MicroSIP

**Platform**: Windows only
**Download**: https://www.microsip.org/

### Configuration Steps

1. **Right-click** MicroSIP system tray icon
2. Select **"Add Account"**
3. Fill in **Account** tab:

   **For Extension 1000**:
   ```
   Account name:    Extension 1000
   SIP Server:      192.168.1.100
   SIP Proxy:       (leave empty)
   Username:        1000
   Domain:          192.168.1.100
   Login:           1000
   Password:        secure1000pass
   ```

4. **Network** tab:
   ```
   Transport:       UDP
   Local port:      (auto)
   Public addr:     (leave empty)
   ```

5. **Advanced** tab:
   ```
   Register:        Unchecked (optional)
   Keep-alive:      0
   ```

6. Click **"Save"**

### Making a Call

- Enter extension in dial box: `1000` or `1001`
- Press Enter or click dial
- Should show "Calling..." then "In call"

### Troubleshooting

**Issue**: "Request Timeout"
- Server IP may be wrong
- Check firewall settings in Windows

**Issue**: No ringing
- Check volume settings
- Ensure speakers/headset are selected

---

## Bria

**Platforms**: iOS, Android
**Download**: App Store / Google Play Store

### Configuration Steps

1. **Open Bria** → Settings → Accounts
2. Tap **"+"** to add account
3. Select **"Manual Setup"** or **"SIP Account"**
4. Fill in:

   **For Extension 1000**:
   ```
   Username:     1000
   Password:     secure1000pass
   Domain:       192.168.1.100
   ```

5. **Advanced Settings**:
   ```
   Transport:           UDP
   Port:                5060
   Outbound Proxy:      (leave empty)
   Registration:        Off (or ignore errors)
   ```

6. Tap **"Save"**

### Making a Call

- Tap dialer
- Enter: `1000` or `1001`
- Tap call button

---

## Generic SIP Client

For any other SIP client, use these settings:

### Basic Configuration

```
Account Type:     SIP
Username:         1000 or 1001
Auth Username:    (same as username)
Password:         secure1000pass or secure1001pass
Display Name:     Extension 1000 (optional)
SIP Server:       [Your Docker host IP]
Server Port:      5060
Transport:        UDP
```

### Advanced Configuration

```
Outbound Proxy:        (empty)
STUN Server:           (empty/disabled)
Registration Expires:  (not needed, use 0 or disable)
Keep-Alive:            (optional)
```

### Codec Settings

**Enable**:
- PCMU (G.711 μ-law) - Codec ID 0
- PCMA (G.711 A-law) - Codec ID 8

**Disable** (for simplicity):
- All other codecs

### Network Settings

```
Local SIP Port:   5060 (or auto)
RTP Port Range:   10000-20000 (or auto)
NAT Traversal:    Disabled (local network)
ICE:              Disabled (local network)
```

---

## Verification Checklist

After configuring your SIP client:

### Test Network Connectivity

```bash
# From your device, ping Docker host
ping [docker_host_ip]

# Should respond with < 10ms latency on local network
```

### Test SIP Connectivity

```bash
# Watch for SIP messages from your client
sudo tcpdump -i any -n 'port 5060 and host [your_device_ip]'

# Make a call from your SIP client
# You should see INVITE messages
```

### Verify in Asterisk

```bash
# Check if endpoint is configured
docker exec asterisk asterisk -rx "pjsip show endpoint 1000"

# Check AOR contact matches your device
docker exec asterisk asterisk -rx "pjsip show aor aor-1000"
```

---

## Common Issues Across All Clients

### Issue 1: "Registration Failed"

**This is expected and normal!**

**Why**: We're using static contacts in `pjsip.conf`, not dynamic registration.

**Solution**: Ignore registration errors. Your client can still make calls without being registered.

**Explanation**:
- Traditional SIP: Client sends REGISTER to advertise its location
- Our setup: Location is hardcoded in `contact=sip:1000@IP:5060`
- Asterisk already knows where to find you

### Issue 2: "No Audio" or "One-Way Audio"

**Causes**:
1. Firewall blocking RTP ports (10000-20000)
2. Wrong network interface selected
3. Codec mismatch

**Solutions**:

```bash
# 1. Allow RTP ports
sudo ufw allow 10000:20000/udp

# 2. Check during call
docker exec asterisk asterisk -rx "rtp show stats"

# 3. Verify codecs
docker exec asterisk asterisk -rx "pjsip show endpoint 1000"
```

### Issue 3: "Call Fails Immediately"

**Diagnosis**:

```bash
# Check if Asterisk sees the INVITE
docker exec -it asterisk asterisk -rvvvvv

# Check if endpoint exists
docker exec asterisk asterisk -rx "pjsip show endpoints"

# Check dialplan
docker exec asterisk asterisk -rx "dialplan show from-internal"
```

**Common causes**:
- Wrong Docker host IP
- Firewall blocking port 5060
- Asterisk not running

### Issue 4: "Can Call Out But Can't Receive"

**Cause**: Contact IP in pjsip.conf doesn't match your device

**Fix**:
1. Find your device IP: `ip addr` or `ipconfig`
2. Edit `asterisk/pjsip.conf`:
   ```ini
   [aor-1000]
   contact=sip:1000@YOUR_ACTUAL_IP:5060
   ```
3. Reload: `docker exec asterisk asterisk -rx "module reload res_pjsip"`

---

## Testing Your Configuration

### Step 1: Make Test Call

- From Extension 1001, dial `1000`
- Should ring on Extension 1000
- Answer and verify two-way audio
- Hang up cleanly

### Step 2: Watch Asterisk CLI

```bash
docker exec -it asterisk asterisk -rvvvvv
```

Expected output:
```
-- PJSIP/1001-00000001 is calling 1000
-- Called PJSIP/1000
-- PJSIP/1000-00000002 is ringing
-- PJSIP/1000-00000002 answered
[Call in progress]
-- Hangup
```

### Step 3: Capture Packets

```bash
sudo tcpdump -i any -n 'port 5060 or portrange 10000-20000' -w /tmp/test.pcap
```

Make a call, then analyze:
```bash
wireshark /tmp/test.pcap
```

---

## Advanced Configuration

### Customize Audio Codecs

Some clients allow codec customization:

**High Quality** (if supported):
- Opus
- G.722 (wideband)

**Low Bandwidth** (if supported):
- G.729 (8 kbit/s) - may require license
- GSM (13 kbit/s)

**Standard** (guaranteed compatible):
- PCMU (ulaw) - 64 kbit/s
- PCMA (alaw) - 64 kbit/s

### Security Settings

For production use (not needed for learning):
- Enable TLS transport (requires certificates)
- Use SRTP for encrypted media
- Strong passwords (not "secure1000pass"!)

---

## Next Steps

After configuring your clients:

1. **Make test calls** - Follow [TESTING.md](../../docs/TESTING.md)
2. **Capture packets** - Analyze SIP/RTP with Wireshark
3. **Run experiments** - Try codec changes, port changes, etc.
4. **Study the flow** - Trace calls through all layers

---

## Additional Resources

- [SETUP.md](../../SETUP.md) - Complete setup guide
- [TESTING.md](../../docs/TESTING.md) - Detailed testing procedures
- [README.md](../../README.md) - Deep technical dive
- SIP Client Documentation - Refer to your specific client's manual
