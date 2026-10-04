# Write Tool — Execution Pipeline

## PURPOSE

This command defines the complete execution pipeline for the write tool.
It covers preflight validation, safe execution, retry policy, and
read-back verification.

## EXECUTION FLOW

```
┌─────────────────────┐
│  Raw tool arguments │
└────────┬────────────┘
         │
         v
┌─────────────────────┐
│  1. Type Check       │  Is raw an object?
│  (normalizeWriteArgs)│  Throw if not
└────────┬────────────┘
         │
         v
┌─────────────────────┐
│  2. Field Validation │  filePath: string, minLength 1
│                      │  content: string
│  Throw on failure    │
└────────┬────────────┘
         │
         v
┌─────────────────────┐
│  3. Stream Check     │  arguments_complete=true
│                      │  filePath_complete=true
│                      │  content_complete=true
│  Throw INCOMPLETE    │  if any false
└────────┬────────────┘
         │
         v
┌─────────────────────┐
│  4. Preflight Log    │  Log diagnostic context
│                      │  (no full content)
└────────┬────────────┘
         │
         v
┌─────────────────────┐
│  5. Write File       │  writeFile(filePath, content, "utf8")
│                      │  Catch IO errors
└────────┬────────────┘
         │
         v
┌─────────────────────┐
│  6. Read-Back        │  readFile(filePath, "utf8")
│  Verification        │  Compare with expected content
│                      │  Throw on mismatch
└────────┬────────────┘
         │
         v
┌─────────────────────┐
│  7. Return Result    │  { ok: true, filePath, bytes, verified: true }
└─────────────────────┘
```

## ERROR HANDLING AT EACH STAGE

### Stage 1 — Type Check Failure

**Input:** `null`, `undefined`, `"string"`, `42`, `[]`

**Action:** Throw `WRITE_VALIDATION_ERROR`

**Message:**
```
WRITE_VALIDATION_ERROR:
write arguments must be an object.
Write operation was not executed.
```

### Stage 2 — Field Validation Failure

**Input:** Missing or invalid `filePath` or `content`

**Action:** Throw `WRITE_VALIDATION_ERROR` with specific field name

**Message examples:**

Missing filePath:
```
WRITE_VALIDATION_ERROR:
Required argument "filePath" is missing or is not a non-empty string.
Write operation was not executed.
Expected schema:
{
  "filePath": "string (minLength 1)",
  "content": "string"
}
```

Missing content:
```
WRITE_VALIDATION_ERROR:
Required argument "content" is missing or is not a string.
Write operation was not executed.
Expected schema:
{
  "filePath": "string",
  "content": "string"
}
```

Both missing:
```
WRITE_VALIDATION_ERROR:
Required arguments "filePath" and "content" are missing or invalid.
Write operation was not executed.
Expected schema:
{
  "filePath": "string (minLength 1)",
  "content": "string"
}
```

### Stage 3 — Stream Incompleteness

**Condition:** Stream ended without finish reason, or one of the
completeness flags is false.

**Action:** Return `INCOMPLETE_TOOL_CALL`, do NOT execute write.

**Message:**
```
INCOMPLETE_TOOL_CALL:
Stream ended without finish reason.
Diagnosis:
  arguments_complete=<true/false>
  filePath_complete=<true/false>
  content_complete=<true/false>
No write was executed.
Retry after receiving a complete tool-call.
```

### Stage 5 — Write IO Error

**Action:** Catch the error, log diagnostic context, throw
`WRITE_EXECUTION_ERROR`.

**Message:**
```
WRITE_EXECUTION_ERROR:
Failed to write file.
filePath: <path>
error: <error message>
```

### Stage 6 — Read-Back Verification Failure

**Action:** Throw `WRITE_VERIFICATION_ERROR`.

**Message:**
```
WRITE_VERIFICATION_ERROR:
write completed but read-back content differs from expected content.
filePath: <path>
expected_length: <n>
actual_length: <m>
```

## RETRY ALGORITHM

```
RETRY_COUNT = 0
MAX_RETRIES = 1

LOOP:
  1. Validate raw arguments (normalizeWriteArgs)
     → If invalid, return structured error, STOP
  
  2. Check stream completeness
     → If incomplete, return INCOMPLETE_TOOL_CALL, STOP
  
  3. Preflight log
  
  4. Execute write (writeFile)
     → On IO error, return WRITE_EXECUTION_ERROR, STOP
  
  5. Read-back verification (readFile + compare)
     → On mismatch, return WRITE_VERIFICATION_ERROR, STOP
  
  6. Return success result
  
  // If any step fails and we haven't retried:
  7. RETRY_COUNT++
  8. If RETRY_COUNT <= MAX_RETRIES:
       Reconstruct arguments from source request
       GOTO 1
     Else:
       Return final error, STOP
```

### Retry Rules

- Maximum ONE automatic retry
- Retry only after reconstructing arguments from the source request
- If the second attempt is also invalid, STOP immediately
- Never retry with the same invalid payload
- Never consider file written without read-back verification

## STREAM LIFECYCLE REQUIREMENTS

The tool executor MUST verify stream completeness before executing write:

### Pre-conditions for Write Execution

All of the following MUST be true:

```
arguments_complete=true
filePath_complete=true
content_complete=true
```

### Stream End Handling

If the response stream ends:

1. Check for `finish_reason` in the response.
2. If `finish_reason` is present and all completeness flags are true → proceed.
3. If `finish_reason` is absent → return `INCOMPLETE_TOOL_CALL`.
4. If any completeness flag is false → return `INCOMPLETE_TOOL_CALL`.
5. Do NOT execute write from a partial tool-call.
6. Do NOT send partial tool-call to the filesystem backend.

### Diagnostic Context on Incomplete Stream

When returning `INCOMPLETE_TOOL_CALL`, include:

```
INCOMPLETE_TOOL_CALL:
  stream_ended_without_finish_reason=true
  arguments_complete=<bool>
  filePath_complete=<bool>
  content_complete=<bool>
  last_delta_type=<type of last delta, if any>
  tool_call_fragment=<truncated fragment, if available>
```

## CALLER-SIDE VALIDATION

Callers (agent code) MUST validate before invoking the write tool:

```
// BEFORE calling write:
const filePath = /* must be string, non-empty */;
const content = /* must be string */;

if (typeof filePath !== "string" || filePath.length === 0) {
  // Do NOT call write
  // Return error to user
}

if (typeof content !== "string") {
  // Do NOT call write
  // Return error to user
}

// Only now call write
await write({ filePath, content });
```

### FORBIDDEN Caller Patterns

```
// NEVER pass undefined
await write({ filePath: undefined, content: generated });

// NEVER pass null
await write({ filePath: null, content: null });

// NEVER use wrong field names
await write({ path: generatedPath, text: generatedContent });

// NEVER call write before async generation completes
const result = await generateContent();
// Don't call write here if result is not yet resolved

// NEVER use positional arguments if tool expects object
await write(generatedPath, generatedContent);

// NEVER pass result of function that returns nothing
const content = someFunctionThatReturnsVoid();
await write({ filePath: path, content }); // content is undefined
```

## SUCCESS RESPONSE FORMAT

```json
{
  "ok": true,
  "filePath": "/absolute/or/project/relative/path",
  "bytes": 1234,
  "verified": true
}
```

## FAILURE RESPONSE FORMAT

```json
{
  "ok": false,
  "error_type": "WRITE_VALIDATION_ERROR | WRITE_EXECUTION_ERROR | WRITE_VERIFICATION_ERROR | INCOMPLETE_TOOL_CALL",
  "message": "<structured error message>",
  "retryable": false
}
```
