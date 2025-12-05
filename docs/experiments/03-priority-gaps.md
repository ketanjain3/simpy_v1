# Experiment 3: Dialplan Priority Gaps

## Learning Objective

Understand how Asterisk executes dialplan priorities and what happens when the sequence has gaps. This experiment demonstrates:
- Sequential priority execution requirements
- What happens when priorities are skipped
- How Asterisk handles execution errors
- The difference between syntax errors and execution errors

## Prerequisites

- Completed basic setup
- Successfully made test calls
- Understand dialplan structure from extensions.conf

## Background Theory

### Dialplan Execution Model

**Normal dialplan**:
```ini
[from-internal]
exten => _XXXX,1,NoOp(Call from ${CALLERID(num)} to ${EXTEN})
exten => _XXXX,2,Answer()
exten => _XXXX,3,Dial(PJSIP/${EXTEN},20)
exten => _XXXX,4,NoOp(Dial completed with status: ${DIALSTATUS})
exten => _XXXX,5,Hangup()
```

**Execution flow**:
1. Match extension pattern (_XXXX matches 1000)
2. Execute priority 1
3. Execute priority 2
4. Execute priority 3
5. ... continue sequentially
6. Stop at Hangup() or when no more priorities

### Priority Sequence Rule

**Critical requirement**: Priorities must be **sequential** starting from 1

```ini
Valid:   1, 2, 3, 4, 5        ✓
Invalid: 1, 2, 4, 5            ✗ (gap at 3)
Invalid: 1, 3, 5, 7            ✗ (gaps everywhere)
Invalid: 0, 1, 2, 3            ✗ (must start at 1)
```

### What Happens with Gaps?

**Asterisk behavior**:
- Executes priority 1 ✓
- Executes priority 2 ✓
- Looks for priority 3 → NOT FOUND
- **Stops execution** → Calls hangup
- Priorities 4, 5, 6... are never executed

---

## Part A: Baseline - Normal Sequential Execution

### Current Configuration

Check current dialplan:

```bash
docker exec asterisk asterisk -rx "dialplan show from-internal"
```

Should see:
```
'_XXXX' =>  1. NoOp(...)
            2. Answer()
            3. Dial(PJSIP/${EXTEN},20)
            4. NoOp(...)
            5. Hangup()
```

✓ Sequential: 1, 2, 3, 4, 5

### Make Baseline Test Call

1. **Watch CLI**:
   ```bash
   docker exec -it asterisk asterisk -rvvvvv
   ```

2. **Make call**: 1001 → 1000

3. **Observe execution**:
   ```
   Executing [1000@from-internal:1] NoOp(...)
   Executing [1000@from-internal:2] Answer(...)
   Executing [1000@from-internal:3] Dial(...)
   Executing [1000@from-internal:4] NoOp(...)
   Executing [1000@from-internal:5] Hangup(...)
   ```

✓ All 5 priorities executed

---

## Part B: Remove Middle Priority (Gap)

### Prediction

**Modification**: Remove priority 3 (Dial command)

**Resulting sequence**: 1, 2, 4, 5 (gap at 3)

**Your Prediction**: What will happen when 1001 calls 1000?
```
[ Write your prediction here ]

Questions to consider:
- Will priorities 1 and 2 execute?
- Will priority 4 execute?
- Will the call connect?
- What will the caller hear?
```

<details>
<summary>Show Expected Outcome</summary>

**Expected behavior**:
- Priority 1 executes ✓ (NoOp logging)
- Priority 2 executes ✓ (Answer - caller hears silence)
- Priority 3 missing → Asterisk stops
- Priorities 4 and 5 never execute
- Call is answered but immediately hangs up
- Caller hears: brief silence, then hangup

</details>

### Procedure

1. **Backup original file**:
   ```bash
   cp asterisk/extensions.conf asterisk/extensions.conf.backup
   ```

2. **Edit `asterisk/extensions.conf`** - Comment out priority 3:
   ```ini
   [from-internal]
   exten => _XXXX,1,NoOp(Call from ${CALLERID(num)} to ${EXTEN})
   exten => _XXXX,2,Answer()
   ; exten => _XXXX,3,Dial(PJSIP/${EXTEN},20)    ← COMMENTED OUT
   exten => _XXXX,4,NoOp(Dial completed with status: ${DIALSTATUS})
   exten => _XXXX,5,Hangup()
   ```

   **Result**: Sequence is now 1, 2, 4, 5 (gap!)

3. **Reload dialplan**:
   ```bash
   docker exec asterisk asterisk -rx "dialplan reload"
   ```

   Should see: `Dialplan reloaded.`

4. **Verify the gap**:
   ```bash
   docker exec asterisk asterisk -rx "dialplan show from-internal"
   ```

   **Expected output**:
   ```
   '_XXXX' =>  1. NoOp(...)
               2. Answer()
               4. NoOp(...)      ← Gap! Priority 3 missing
               5. Hangup()
   ```

5. **Watch Asterisk CLI**:
   ```bash
   docker exec -it asterisk asterisk -rvvvvv
   ```

6. **Make test call**: 1001 → 1000

### Observations

**In Asterisk CLI**, you should see:

```
-- PJSIP/1001-00000001 is calling 1000
-- Executing [1000@from-internal:1] NoOp("PJSIP/1001-00000001", "Call from 1001 to 1000") in new stack
-- Executing [1000@from-internal:2] Answer("PJSIP/1001-00000001", "") in new stack
-- Auto fallthrough, channel 'PJSIP/1001-00000001' status is 'UNKNOWN'
```

**Key line**: "Auto fallthrough" - Asterisk stopped because priority 3 doesn't exist

**What caller experiences**:
1. Dialing tone
2. Brief silence (call answered)
3. Immediate hangup

**What did NOT happen**:
- Priority 3 (Dial) - never executed
- Priority 4 (NoOp log) - never reached
- Priority 5 (Hangup) - never reached

### Explanation

```
Priority 1: NoOp    → Executes ✓
Priority 2: Answer  → Executes ✓
Priority 3: ???     → NOT FOUND → STOP!
Priority 4: NoOp    → Never reached
Priority 5: Hangup  → Never reached
```

**"Auto fallthrough"**: Asterisk's term for "I ran out of priorities to execute"

**Why this matters**:
- No Dial() = No outbound call to 1000
- No Hangup() = Asterisk auto-hangs up
- Priorities 4-5 are "orphaned" - defined but never executed

---

## Part C: Multiple Gaps

### Prediction

**Modification**: Remove priorities 2 and 4

**Resulting sequence**: 1, 3, 5 (gaps at 2 and 4)

**Your Prediction**: How far will execution get?
```
[ Your answer: ]
```

### Procedure

1. **Edit `asterisk/extensions.conf`**:
   ```ini
   [from-internal]
   exten => _XXXX,1,NoOp(Call from ${CALLERID(num)} to ${EXTEN})
   ; exten => _XXXX,2,Answer()                                      ← COMMENTED
   exten => _XXXX,3,Dial(PJSIP/${EXTEN},20)
   ; exten => _XXXX,4,NoOp(Dial completed with status: ${DIALSTATUS})  ← COMMENTED
   exten => _XXXX,5,Hangup()
   ```

2. **Reload**:
   ```bash
   docker exec asterisk asterisk -rx "dialplan reload"
   ```

3. **Verify**:
   ```bash
   docker exec asterisk asterisk -rx "dialplan show from-internal"
   ```

   **Expected**:
   ```
   '_XXXX' =>  1. NoOp(...)
               3. Dial(...)      ← Gap at 2!
               5. Hangup()       ← Gap at 4!
   ```

4. **Test call**: 1001 → 1000

### Expected Behavior

**Execution**:
- Priority 1: Executes ✓
- Priority 2: Missing → STOP

**Result**: Exactly the same as before - stops after priority 1

**Key insight**: First gap stops execution, subsequent gaps don't matter

---

## Part D: Start at Wrong Number

### Prediction

**Modification**: Start at priority 2 instead of 1

**Sequence**: 2, 3, 4, 5, 6 (no priority 1)

**Your Prediction**: Will the dialplan execute at all?
```
[ Your answer: ]
```

<details>
<summary>Show Expected Outcome</summary>

**Expected**: Dialplan will NOT execute at all

**Reason**: Asterisk ALWAYS looks for priority 1 first. If priority 1 doesn't exist, the extension doesn't match.

</details>

### Procedure

1. **Edit `asterisk/extensions.conf`**:
   ```ini
   [from-internal]
   ; exten => _XXXX,1,NoOp(Call from ${CALLERID(num)} to ${EXTEN})  ← COMMENTED
   exten => _XXXX,2,Answer()
   exten => _XXXX,3,Dial(PJSIP/${EXTEN},20)
   exten => _XXXX,4,NoOp(Dial completed with status: ${DIALSTATUS})
   exten => _XXXX,5,Hangup()
   ```

2. **Reload**:
   ```bash
   docker exec asterisk asterisk -rx "dialplan reload"
   ```

3. **Check dialplan**:
   ```bash
   docker exec asterisk asterisk -rx "dialplan show from-internal"
   ```

   **Expected**:
   ```
   '_XXXX' =>  2. Answer()       ← Starts at 2!
               3. Dial(...)
               4. NoOp(...)
               5. Hangup()
   ```

4. **Test call**: 1001 → 1000

### Expected Behavior

**In Asterisk CLI**:
```
-- PJSIP/1001-00000001 is calling 1000
-- Sent into invalid extension '1000' in context 'from-internal', but no invalid handler
```

**Result**: Extension doesn't match at all!

**Why?**:
- Asterisk looks for: `_XXXX,1`
- Not found
- Extension is considered non-existent
- May trigger invalid extension handler (`i` extension)

**Caller hears**: "The number you have dialed is not in service" or fast busy

---

## Part E: Fix with "n" Priority (Modern Alternative)

### Background

**Modern dialplan** can use `n` for "next":

```ini
exten => _XXXX,1,NoOp(...)
exten => _XXXX,n,Answer()        ; n = "next" (becomes 2)
exten => _XXXX,n,Dial(...)       ; n = "next" (becomes 3)
exten => _XXXX,n,NoOp(...)       ; n = "next" (becomes 4)
exten => _XXXX,n,Hangup()        ; n = "next" (becomes 5)
```

**Advantage**: No need to manually number - Asterisk auto-calculates

### Test with "n" Priority

1. **Edit `asterisk/extensions.conf`**:
   ```ini
   [from-internal]
   exten => _XXXX,1,NoOp(Call from ${CALLERID(num)} to ${EXTEN})
   exten => _XXXX,n,Answer()
   exten => _XXXX,n,Dial(PJSIP/${EXTEN},20)
   exten => _XXXX,n,NoOp(Dial completed with status: ${DIALSTATUS})
   exten => _XXXX,n,Hangup()
   ```

2. **Reload**:
   ```bash
   docker exec asterisk asterisk -rx "dialplan reload"
   ```

3. **Verify Asterisk expanded "n" to numbers**:
   ```bash
   docker exec asterisk asterisk -rx "dialplan show from-internal"
   ```

   **Expected**:
   ```
   '_XXXX' =>  1. NoOp(...)
               2. Answer()       ← "n" became 2
               3. Dial(...)      ← "n" became 3
               4. NoOp(...)      ← "n" became 4
               5. Hangup()       ← "n" became 5
   ```

4. **Test call**: Should work normally!

**Benefit**: If you add/remove a step, you don't need to renumber everything

---

## Part F: Restore Original Configuration

1. **Restore from backup**:
   ```bash
   cp asterisk/extensions.conf.backup asterisk/extensions.conf
   ```

   Or manually ensure:
   ```ini
   [from-internal]
   exten => _XXXX,1,NoOp(Call from ${CALLERID(num)} to ${EXTEN})
   exten => _XXXX,2,Answer()
   exten => _XXXX,3,Dial(PJSIP/${EXTEN},20)
   exten => _XXXX,4,NoOp(Dial completed with status: ${DIALSTATUS})
   exten => _XXXX,5,Hangup()
   ```

2. **Reload**:
   ```bash
   docker exec asterisk asterisk -rx "dialplan reload"
   ```

3. **Verify**:
   ```bash
   docker exec asterisk asterisk -rx "dialplan show from-internal"
   ```

4. **Test call** to confirm restoration

---

## Summary and Key Learnings

### Priority Sequence Rules

1. **Must start at 1**:
   - Extension execution begins at priority 1
   - No priority 1 = extension doesn't match

2. **Must be sequential**:
   - 1, 2, 3, 4, 5... ✓
   - 1, 2, 4, 5... ✗ (execution stops at gap)

3. **Execution stops at first gap**:
   - All priorities before gap execute
   - All priorities after gap are orphaned

4. **Auto fallthrough**:
   - When priorities run out, Asterisk auto-hangs up
   - Message: "Auto fallthrough"

### Modern Alternative: "n" Priority

**Benefits**:
- Automatic numbering
- Easy to insert/remove steps
- Less error-prone

**Syntax**:
```ini
exten => 1000,1,Application()
exten => 1000,n,NextApplication()
exten => 1000,n(label),LabeledApplication()
exten => 1000,n,Hangup()
```

**Labels** (optional):
```ini
exten => 1000,n(answer),Answer()
exten => 1000,n(dial),Dial(...)
exten => 1000,n,Goto(answer)  ; Jump to label
```

### Common Mistakes

**Mistake 1**: Editing with gaps
```ini
; Wrong - don't do this:
exten => 1000,1,Answer()
exten => 1000,3,Dial(...)  ; Skipped 2!
```

**Fix**: Use sequential numbers or "n"

**Mistake 2**: Copy-paste errors
```ini
; Wrong - copied from different extension:
exten => 1000,1,Answer()
exten => 1000,2,Dial(PJSIP/1000,20)
exten => 2000,3,Hangup()  ; Oops! Wrong extension number
```

**Fix**: Double-check extension numbers match

**Mistake 3**: Commenting without renumbering
```ini
; Wrong:
exten => 1000,1,Answer()
exten => 1000,2,NoOp(Debug info)
; exten => 1000,3,Wait(1)  ; Commented for debugging
exten => 1000,4,Dial(...)  ; Gap at 3!
```

**Fix**: Use "n" priority or renumber

### Debugging Dialplan Issues

**Check for gaps**:
```bash
docker exec asterisk asterisk -rx "dialplan show from-internal"
```

Look for missing sequence numbers.

**Test specific extension**:
```bash
docker exec asterisk asterisk -rx "dialplan show 1000@from-internal"
```

**Reload and watch for errors**:
```bash
docker exec asterisk asterisk -rx "dialplan reload"
```

If syntax errors, shows:
```
[WARNING] Ignoring duplicate extension...
[ERROR] Unable to register extension...
```

**Watch execution in CLI**:
```bash
docker exec -it asterisk asterisk -rvvvvv
```

See each priority execute in real-time.

### Best Practices

1. **Use "n" priority** for most cases
   ```ini
   exten => _XXXX,1,Answer()
   exten => _XXXX,n,Dial(...)
   exten => _XXXX,n,Hangup()
   ```

2. **Add labels for readability**:
   ```ini
   exten => _XXXX,1,Answer()
   exten => _XXXX,n(dial),Dial(...)
   exten => _XXXX,n(hangup),Hangup()
   ```

3. **Test after every change**:
   ```bash
   docker exec asterisk asterisk -rx "dialplan reload"
   docker exec asterisk asterisk -rx "dialplan show from-internal"
   ```

4. **Keep backup**:
   ```bash
   cp asterisk/extensions.conf asterisk/extensions.conf.backup
   ```

5. **Use version control** (git) to track changes

### Verification Commands

```bash
# Show entire dialplan
docker exec asterisk asterisk -rx "dialplan show"

# Show specific context
docker exec asterisk asterisk -rx "dialplan show from-internal"

# Show specific extension
docker exec asterisk asterisk -rx "dialplan show 1000@from-internal"

# Reload dialplan
docker exec asterisk asterisk -rx "dialplan reload"

# Verify no syntax errors in logs
docker compose logs | grep -i error
```

---

## Advanced Exercises

1. **Conditional Execution**:
   - Use GotoIf() to jump based on conditions
   - Test priority jumping

2. **Subroutines**:
   - Use GoSub() to call subroutines
   - Test return to correct priority

3. **Include Contexts**:
   - Create multiple contexts with include
   - Test priority inheritance

---

## Related Concepts

### Priority vs. Step

- **Priority**: Numbered position in execution sequence
- **Step**: Can have labels: `n(label)`
- Both terms often used interchangeably

### Execution Flow Control

**Jump commands**:
- `Goto(context,exten,priority)` - Jump to different location
- `GotoIf(condition?label1:label2)` - Conditional jump
- `GoSub(context,exten,priority)` - Call subroutine
- `Return()` - Return from subroutine

**Example**:
```ini
exten => 1000,1,Answer()
exten => 1000,n,GotoIf($["${CALLERID(num)}" = "1001"]?allowed:denied)
exten => 1000,n(allowed),Dial(PJSIP/1000,20)
exten => 1000,n,Hangup()
exten => 1000,n(denied),Playback(access-denied)
exten => 1000,n,Hangup()
```

---

## Next Steps

After completing all three experiments:

1. **Try your own experiments**:
   - Change other configurations
   - Predict outcomes before testing
   - Verify with commands and captures

2. **Study the README**:
   - Deep dive into each layer
   - Understand the full architecture

3. **Build new features**:
   - Add voicemail
   - Implement call forwarding
   - Create auto-attendant

4. **Scale the system**:
   - Add more endpoints
   - Configure trunks to external providers
   - Implement call routing rules

---

## References

- README.md Section 6: Dialplan Deep Dive
- CLAUDE.md: Dialplan Structure and Variables
- Asterisk Documentation: Dialplan Fundamentals
- extensions.conf comments (in your config file)
