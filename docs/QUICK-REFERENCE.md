# Asterisk PJSIP Quick Reference

One-page reference for common operations in your Asterisk PJSIP learning environment.

---

## Quick Start

```bash
# Start system
./setup.sh

# Or manually
docker compose up -d

# Access CLI
docker exec -it asterisk asterisk -rvvvvv

# Stop system
docker compose down
```

---

## Docker Commands

### Container Management
```bash
# Start
docker compose up -d

# Stop
docker compose down

# Restart
docker compose restart

# Rebuild
docker compose build --no-cache

# View logs
docker compose logs -f
docker compose logs --tail=50

# Container status
docker compose ps
docker ps | grep asterisk
```

### Container Access
```bash
# Asterisk CLI (interactive, high verbosity)
docker exec -it asterisk asterisk -rvvvvv

# Execute single command
docker exec asterisk asterisk -rx "COMMAND"

# Shell access
docker exec -it asterisk /bin/bash
```

### Network Info
```bash
# Container IP
docker inspect asterisk | grep IPAddress

# Port mappings
docker port asterisk

# Check socket listening
docker exec asterisk netstat -ulnp | grep asterisk
```

---

## Asterisk CLI Commands

### General Status
```bash
# Asterisk version
core show version

# Uptime and system info
core show uptime

# Active channels (calls)
core show channels

# Set verbosity
core set verbose 5

# Help
help
help <command>
```

### PJSIP Commands
```bash
# Show all endpoints
pjsip show endpoints

# Specific endpoint details
pjsip show endpoint 1000

# Show transports
pjsip show transports

# Show AORs (contacts)
pjsip show aors
pjsip show aor aor-1000

# Show authentication
pjsip show auths
pjsip show auth auth-1000
```

### Dialplan Commands
```bash
# Show all contexts
dialplan show

# Show specific context
dialplan show from-internal

# Show specific extension
dialplan show 1000@from-internal

# Reload dialplan (no downtime)
dialplan reload
```

### RTP/Media Commands
```bash
# Show RTP statistics (during call)
rtp show stats

# Show active RTP sessions
rtp show all
```

### Module Commands
```bash
# List all modules
module show

# Show specific modules
module show like pjsip
module show like codec

# Load module
module load res_pjsip.so

# Unload module
module unload chan_sip.so

# Reload module (common for PJSIP)
module reload res_pjsip
```

---

## Configuration Files

### File Locations (in project)
```
asterisk/pjsip.conf        # SIP configuration
asterisk/extensions.conf   # Dialplan
asterisk/modules.conf      # Module loading
docker/entrypoint.sh       # Container startup
Dockerfile                 # Container build
docker-compose.yml         # Orchestration
```

### File Locations (in container)
```
/etc/asterisk/pjsip.conf
/etc/asterisk/extensions.conf
/etc/asterisk/modules.conf
/var/log/asterisk/messages
/usr/lib/asterisk/modules/
```

### Reload Configuration
```bash
# Dialplan changes (no restart)
docker exec asterisk asterisk -rx "dialplan reload"

# PJSIP changes (no restart)
docker exec asterisk asterisk -rx "module reload res_pjsip"

# Transport/port changes (REQUIRES restart)
docker compose restart
```

---

## Network Debugging

### Packet Capture
```bash
# Capture SIP only
sudo tcpdump -i any -n -A 'port 5060'

# Capture SIP + RTP
sudo tcpdump -i any -n 'port 5060 or portrange 10000-20000'

# Save to file for Wireshark
sudo tcpdump -i any -n 'port 5060 or portrange 10000-20000' -w /tmp/call.pcap

# Read from file
sudo tcpdump -r /tmp/call.pcap -n -A 'port 5060'

# Analyze with Wireshark
wireshark /tmp/call.pcap &
```

### Network Status
```bash
# Check listening ports (host)
sudo netstat -ulnp | grep 5060
sudo ss -ulnp | grep 5060

# Check listening ports (container)
docker exec asterisk netstat -ulnp | grep asterisk

# Check iptables NAT rules
sudo iptables -t nat -L DOCKER -n | grep 5060

# Test connectivity
ping [client_ip]
telnet [server_ip] 5060  # Will fail (UDP), but tests routing
```

---

## Verification Scripts

### Run Verification
```bash
# Network layer
./scripts/verify-network.sh

# PJSIP configuration
./scripts/verify-pjsip.sh

# Dialplan configuration
./scripts/verify-dialplan.sh

# Complete diagnostic (all layers)
./scripts/diagnose.sh

# With specific client IP
./scripts/diagnose.sh 192.168.1.105
```

---

## Common Workflows

### Make Test Call
```bash
# Terminal 1: Watch Asterisk
docker exec -it asterisk asterisk -rvvvvv

# Terminal 2: Capture packets
sudo tcpdump -i any -n 'port 5060 or portrange 10000-20000' -w /tmp/call.pcap

# Terminal 3: View logs
docker compose logs -f

# Make call from SIP client: 1001 → 1000
# Observe in all terminals
```

### Troubleshoot Call Failure
```bash
# 1. Check container is running
docker ps | grep asterisk

# 2. Check endpoints exist
docker exec asterisk asterisk -rx "pjsip show endpoints"

# 3. Check dialplan
docker exec asterisk asterisk -rx "dialplan show from-internal"

# 4. Check for errors
docker compose logs | grep -i error

# 5. Run full diagnostic
./scripts/diagnose.sh
```

### Change Configuration
```bash
# 1. Edit config file
vi asterisk/pjsip.conf

# 2. Validate syntax (optional)
cat asterisk/pjsip.conf

# 3. Reload (if not transport change)
docker exec asterisk asterisk -rx "module reload res_pjsip"

# 4. Verify change
docker exec asterisk asterisk -rx "pjsip show endpoint 1000"

# 5. Test call
```

### Debug Audio Issues
```bash
# During active call:

# 1. Check RTP flowing
docker exec asterisk asterisk -rx "rtp show stats"

# 2. Capture RTP packets
sudo tcpdump -i any -n 'portrange 10000-20000'

# 3. Check codecs match
docker exec asterisk asterisk -rx "pjsip show endpoint 1000"
docker exec asterisk asterisk -rx "pjsip show endpoint 1001"

# 4. Verify firewall allows RTP
sudo ufw status | grep 10000
```

---

## Configuration Reference

### pjsip.conf Structure
```ini
[transport-udp]
type=transport
protocol=udp
bind=0.0.0.0:5060

[endpoint_id]
type=endpoint
transport=transport-udp
aors=aor_id
auth=auth_id
context=from-internal
allow=!all,ulaw,alaw

[aor_id]
type=aor
contact=sip:user@ip:port
max_contacts=1

[auth_id]
type=auth
auth_type=userpass
username=user
password=pass
```

### extensions.conf Structure
```ini
[context]
exten => pattern,priority,Application(args)

; Example:
exten => _XXXX,1,Answer()
exten => _XXXX,2,Dial(PJSIP/${EXTEN},20)
exten => _XXXX,3,Hangup()

; Or with 'n' (next) priority:
exten => _XXXX,1,Answer()
exten => _XXXX,n,Dial(PJSIP/${EXTEN},20)
exten => _XXXX,n,Hangup()
```

### Dialplan Patterns
```
X = any digit 0-9
Z = any digit 1-9
N = any digit 2-9
. = wildcard, matches anything

_XXXX   = any 4-digit number
_1XX    = 100-199
_NXXXXXX = 7-digit number starting 2-9
_.       = matches any extension
```

### Dialplan Variables
```
${EXTEN}            = Dialed extension
${CALLERID(num)}    = Caller ID number
${CALLERID(name)}   = Caller ID name
${DIALSTATUS}       = Result of Dial()
${CHANNEL}          = Current channel name
```

---

## SIP Client Configuration

### Settings for Any Client
```
Server:       [Docker host IP]
Port:         5060
Transport:    UDP
Username:     1000 or 1001
Password:     secure1000pass or secure1001pass
Codecs:       ulaw, alaw (PCMU, PCMA)
```

### Find Docker Host IP
```bash
hostname -I | awk '{print $1}'
# Example output: 192.168.1.100
```

### Find Your Device IP
```bash
# Linux/Mac
ip addr show | grep "inet " | grep -v "127.0.0.1"

# Windows
ipconfig
```

---

## Error Messages

### "488 Not Acceptable Here"
**Cause**: No common codec between endpoints
**Fix**: Check `allow=` in pjsip.conf, ensure overlap

### "404 Not Found"
**Cause**: Extension doesn't exist in dialplan
**Fix**: Check dialplan has pattern matching extension

### "480 Temporarily Unavailable"
**Cause**: Destination endpoint not reachable
**Fix**: Check AOR contact IP, verify device is on network

### "Auto fallthrough"
**Cause**: Dialplan priority gap or missing priorities
**Fix**: Check priorities are sequential (1,2,3...)

### "Request Timeout"
**Cause**: SIP messages not reaching Asterisk
**Fix**: Check firewall, port mappings, container is running

---

## Port Reference

### SIP Signaling
- **5060/udp** - Standard SIP port
- **5061/tcp** - SIP over TLS (not used in basic setup)

### RTP Media
- **10000-20000/udp** - RTP voice packets
- Configurable range in rtp.conf

### Container Ports
```yaml
# docker-compose.yml
ports:
  - "5060:5060/udp"          # SIP
  - "10000-20000:10000-20000/udp"  # RTP
```

---

## File Paths Reference

### Local (Project Directory)
```
./setup.sh                          # Automated setup
./scripts/verify-network.sh         # Network verification
./scripts/verify-pjsip.sh           # PJSIP verification
./scripts/verify-dialplan.sh        # Dialplan verification
./scripts/diagnose.sh               # Full diagnostic
./asterisk/pjsip.conf               # PJSIP config
./asterisk/extensions.conf          # Dialplan
./asterisk/modules.conf             # Modules
./docker/entrypoint.sh              # Startup script
./Dockerfile                        # Container definition
./docker-compose.yml                # Orchestration
```

### Documentation
```
./README.md                         # Comprehensive guide
./SETUP.md                          # Setup instructions
./CLAUDE.md                         # Development guide
./docs/TESTING.md                   # Testing procedures
./docs/QUICK-REFERENCE.md           # This file
./docs/experiments/01-*.md          # Experiment guides
./examples/sip-clients/README.md    # Client configuration
```

---

## Useful One-Liners

### Quick Status Check
```bash
# Everything in one view
docker ps | grep asterisk && \
docker exec asterisk asterisk -rx "pjsip show endpoints" && \
docker exec asterisk asterisk -rx "core show channels"
```

### Watch Call Activity
```bash
# Continuously show active channels
watch -n 1 'docker exec asterisk asterisk -rx "core show channels"'
```

### Find Errors in Logs
```bash
docker compose logs | grep -i "error\|warning\|fail"
```

### Check Full System Health
```bash
./scripts/diagnose.sh && \
echo "System is healthy!"
```

### Backup Configuration
```bash
tar czf asterisk-backup-$(date +%Y%m%d).tar.gz asterisk/
```

### Restore Configuration
```bash
tar xzf asterisk-backup-20241205.tar.gz
docker compose restart
```

---

## Emergency Fixes

### Container Won't Start
```bash
# Check logs
docker compose logs

# Rebuild from scratch
docker compose down
docker compose build --no-cache
docker compose up -d
```

### Configuration Messed Up
```bash
# Restore from git (if using version control)
git checkout asterisk/pjsip.conf
docker compose restart

# Or restore from backup
cp asterisk/pjsip.conf.backup asterisk/pjsip.conf
docker exec asterisk asterisk -rx "module reload res_pjsip"
```

### Can't Access CLI
```bash
# Check if container is running
docker ps | grep asterisk

# If not running, start it
docker compose up -d

# Try again
docker exec -it asterisk asterisk -rvvvvv
```

### Calls Not Working
```bash
# Quick diagnostic
./scripts/diagnose.sh

# Check each layer manually
docker ps | grep asterisk              # Container running?
docker port asterisk 5060/udp          # Port mapped?
docker exec asterisk netstat -ulnp     # Socket listening?
docker exec asterisk asterisk -rx "pjsip show endpoints"  # Endpoints configured?
```

---

## Links to Full Documentation

- **Complete Setup**: [SETUP.md](SETUP.md)
- **Testing Guide**: [docs/TESTING.md](docs/TESTING.md)
- **Deep Dive**: [README.md](README.md)
- **Development**: [CLAUDE.md](CLAUDE.md)
- **Experiments**: [docs/experiments/](docs/experiments/)
- **Client Config**: [examples/sip-clients/README.md](examples/sip-clients/README.md)

---

## Support Commands

```bash
# Get help from Asterisk CLI
help
help pjsip

# Show Asterisk documentation
man asterisk

# Check Asterisk docs online
# https://docs.asterisk.org/
```

---

**Quick tip**: Bookmark this file for fast reference during learning!
