# Experiment 1: Change SIP Port

## Learning Objective

Understand how the PJSIP transport binding works and what happens when you change the SIP signaling port. This experiment demonstrates:
- How the `bind` parameter creates a UDP socket
- The relationship between configuration and network layer
- How Docker port mappings interact with Asterisk configuration
- The difference between container ports and host ports

## Prerequisites

- Completed basic setup and successfully made a test call
- Asterisk container is currently running on port 5060

## Background Theory

**SIP Transport Architecture:**

1. **Configuration Layer** (`pjsip.conf`):
   ```ini
   [transport-udp]
   type=transport
   protocol=udp
   bind=0.0.0.0:5060
   ```

2. **Socket Creation** (inside container):
   - Asterisk calls `socket(AF_INET, SOCK_DGRAM, ...)`
   - Then `bind(fd, 0.0.0.0, 5060)`
   - Socket listens on all interfaces, port 5060

3. **Docker Port Mapping** (`docker-compose.yml`):
   ```yaml
   ports:
     - "5060:5060/udp"
   ```
   - Maps host port 5060 → container port 5060
   - Creates iptables DNAT rule

4. **SIP Client Connection**:
   - Client sends to: `host_ip:5060`
   - iptables NAT: `host:5060` → `container:5060`
   - Asterisk receives on socket bound to port 5060

**What we're testing:** Changing the port at each layer and observing the effects.

---

## Part A: Change Container Port Only

### Prediction

**Question**: If we change the bind port in `pjsip.conf` but not in `docker-compose.yml`, what will happen?

**Your Prediction** (write before testing):
```
When SIP clients connect to host:5060...
[ Write your prediction here ]
```

<details>
<summary>Show Expected Outcome</summary>

**Expected**: SIP messages will not be received by Asterisk because:
1. iptables NAT forwards to container:5060
2. But Asterisk is now listening on container:5062
3. Packets arrive at container:5060 with nothing listening
4. Connection timeout

</details>

### Procedure

1. **Stop the container**:
   ```bash
   docker compose down
   ```

2. **Edit `asterisk/pjsip.conf`** - Change transport binding:
   ```ini
   [transport-udp]
   type=transport
   protocol=udp
   bind=0.0.0.0:5062    # Changed from 5060 to 5062
   ```

3. **Start container** (without changing docker-compose.yml):
   ```bash
   docker compose up -d
   ```

4. **Verify socket binding inside container**:
   ```bash
   docker exec asterisk netstat -ulnp | grep asterisk
   ```

   **Expected output**:
   ```
   udp  0  0  0.0.0.0:5062  0.0.0.0:*  <pid>/asterisk
   ```

   ✓ Asterisk is now listening on port 5062 **inside the container**

5. **Check Docker port mapping**:
   ```bash
   docker port asterisk 5060/udp
   ```

   **Expected output**:
   ```
   0.0.0.0:5060
   ```

   ✓ Docker is still mapping host:5060 → container:5060

6. **Check iptables NAT** (requires sudo):
   ```bash
   sudo iptables -t nat -L DOCKER -n | grep 5060
   ```

   ✓ NAT rule still forwards to container:5060

7. **Test with SIP client**:
   - Try to connect or make a call
   - Client should timeout or show "No response from server"

8. **Capture packets**:
   ```bash
   # Terminal 1: Capture on host
   sudo tcpdump -i any -n port 5060

   # Terminal 2: Capture inside container
   docker exec asterisk tcpdump -i eth0 -n port 5060

   # Terminal 3: Try to make a call
   ```

### Observations

**What to record**:

1. **Host capture** (Terminal 1):
   - Do SIP packets arrive at host? **[Yes/No]**
   - Packet source and destination?

2. **Container capture** (Terminal 2):
   - Do packets arrive at container eth0? **[Yes/No]**
   - If yes, are they reaching anything?

3. **Asterisk CLI**:
   ```bash
   docker exec -it asterisk asterisk -rvvvvv
   ```
   - Does Asterisk show any activity? **[Yes/No]**

4. **Socket mismatch**:
   ```bash
   # Packets arrive at container:5060
   docker exec asterisk tcpdump -i eth0 -n port 5060

   # But Asterisk listens on container:5062
   docker exec asterisk netstat -ulnp | grep asterisk
   ```

### Explanation

**Why it fails:**

```
SIP Client → host:5060
                ↓
         (iptables DNAT)
                ↓
       container eth0:5060
                ↓
         [Nothing listening!]
                X
       (Asterisk on 5062)
```

**The mismatch:**
- Docker forwards: `host:5060` → `container:5060`
- Asterisk listens: `container:5062`
- Port 5060 inside container has no listener

**Key insight:** The container port in `bind=` must match the container port in Docker's port mapping.

---

## Part B: Change Both Container and Host Ports

### Prediction

**Question**: If we change both `bind=` in pjsip.conf AND the port mapping in docker-compose.yml, will it work?

**Your Prediction**:
```
[ Write your prediction here ]
```

### Procedure

1. **Stop container**:
   ```bash
   docker compose down
   ```

2. **Keep `pjsip.conf` change** (still bind to 5062):
   ```ini
   [transport-udp]
   bind=0.0.0.0:5062
   ```

3. **Edit `docker-compose.yml`** - Update port mapping:
   ```yaml
   ports:
     - "5062:5062/udp"  # Changed from "5060:5060/udp"
   ```

4. **Start container**:
   ```bash
   docker compose up -d
   ```

5. **Verify the chain**:

   a. **Socket binding**:
   ```bash
   docker exec asterisk netstat -ulnp | grep asterisk
   # Expected: 0.0.0.0:5062
   ```

   b. **Port mapping**:
   ```bash
   docker port asterisk 5062/udp
   # Expected: 0.0.0.0:5062
   ```

   c. **iptables NAT**:
   ```bash
   sudo iptables -t nat -L DOCKER -n | grep 5062
   # Expected: DNAT rule for 5062
   ```

6. **Update SIP clients**:
   - Change server port from 5060 → 5062
   - Example: Server = `192.168.1.100:5062`

7. **Test call**:
   - Make a test call
   - Should work normally!

8. **Verify in Asterisk CLI**:
   ```bash
   docker exec -it asterisk asterisk -rvvvvv
   ```

   Should see normal call processing.

### Observations

**Trace the full path**:

```bash
# 1. Client sends to host:5062
sudo tcpdump -i any -n port 5062

# 2. Packet arrives at container:5062
docker exec asterisk tcpdump -i eth0 -n port 5062

# 3. Asterisk receives on socket 5062
docker exec asterisk netstat -ulnp | grep 5062

# 4. PJSIP shows transport active
docker exec asterisk asterisk -rx "pjsip show transports"
```

**Success path:**
```
SIP Client → host:5062
                ↓
         (iptables DNAT)
                ↓
       container eth0:5062
                ↓
     Asterisk socket:5062 ✓
```

### Explanation

**Why it works now:**

All layers are aligned:
1. **SIP client** → sends to host:5062
2. **Docker iptables** → NAT: host:5062 → container:5062
3. **Asterisk socket** → listening on container:5062

**Key insight:** Port changes require updating:
1. Asterisk configuration (`bind=`)
2. Docker port mapping (docker-compose.yml)
3. SIP client settings
4. Container restart (transport changes need full restart)

---

## Part C: Standard vs Non-Standard Ports

### Background

- **Standard SIP port**: 5060 (well-known, defined in RFC 3261)
- **Non-standard port**: Anything else (5062, 5080, 15060, etc.)

### Implications

1. **SIP clients**: May default to 5060, must explicitly specify others
2. **Firewalls**: Rules often written for standard ports
3. **Troubleshooting**: Tools assume 5060 unless told otherwise

### Test: Use Non-Standard Port

Keep configuration at 5062, test:

1. **tcpdump must specify port**:
   ```bash
   # Correct
   sudo tcpdump -i any -n port 5062

   # Wrong (would miss packets)
   sudo tcpdump -i any -n sip
   ```

2. **Wireshark filter**:
   ```
   # Needs explicit port
   udp.port == 5062

   # Not just "sip" (assumes 5060)
   ```

---

## Part D: Restore Default Configuration

After experiments, restore to standard port:

1. **Edit `asterisk/pjsip.conf`**:
   ```ini
   [transport-udp]
   bind=0.0.0.0:5060
   ```

2. **Edit `docker-compose.yml`**:
   ```yaml
   ports:
     - "5060:5060/udp"
   ```

3. **Restart**:
   ```bash
   docker compose down
   docker compose up -d
   ```

4. **Update SIP clients** back to port 5060

5. **Verify**:
   ```bash
   docker exec asterisk netstat -ulnp | grep 5060
   docker port asterisk 5060/udp
   docker exec asterisk asterisk -rx "pjsip show transports"
   ```

---

## Summary and Key Learnings

### What You Learned

1. **Transport Binding**:
   - `bind=0.0.0.0:PORT` creates a UDP socket on specified port
   - Asterisk must restart for transport changes

2. **Port Mapping Alignment**:
   - Docker maps: `host_port:container_port`
   - Asterisk binds: `container_port`
   - These MUST match for SIP to work

3. **Network Layers**:
   - Application layer: Asterisk listens on socket
   - Container layer: Docker port mapping
   - Host layer: iptables NAT rules
   - Client layer: SIP destination address

4. **Configuration Reload**:
   - Dialplan changes: `dialplan reload` (no restart)
   - PJSIP endpoint changes: `module reload res_pjsip` (no restart)
   - **Transport changes: REQUIRE full container restart**

### Verification Commands

```bash
# Check each layer systematically
docker exec asterisk netstat -ulnp | grep asterisk        # Layer 1: Socket
docker port asterisk                                       # Layer 2: Docker mapping
sudo iptables -t nat -L DOCKER -n | grep asterisk        # Layer 3: NAT rules
docker exec asterisk asterisk -rx "pjsip show transports" # Layer 4: PJSIP state
```

### Questions to Consider

1. Why do transport changes require a restart but endpoint changes don't?
   <details>
   <summary>Answer</summary>
   Transport binding creates a system socket (OS-level resource) that can't be changed while the process is running. Endpoints are just in-memory configuration objects in PJSIP's sorcery database.
   </details>

2. What would happen if you changed docker-compose.yml to `"5060:5062/udp"`?
   <details>
   <summary>Answer</summary>
   Clients connect to host:5060, Docker forwards to container:5062, and if Asterisk binds to 5062, it works! Host and container ports don't need to match - the mapping is arbitrary.
   </details>

3. Can multiple services bind to the same port?
   <details>
   <summary>Answer</summary>
   No - each port can have only one listener. Attempt to bind to an already-bound port fails with "Address already in use" error.
   </details>

---

## Next Experiments

- **Experiment 2**: Codec Negotiation - What happens with incompatible codecs?
- **Experiment 3**: Dialplan Priority Gaps - Test priority sequencing requirements

---

## References

- README.md Section 5: PJSIP Configuration Deep Dive
- README.md Section 3: Docker Networking Architecture
- CLAUDE.md: Common Commands - "Configuration Reloading"
