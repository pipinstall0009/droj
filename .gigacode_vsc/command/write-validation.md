# Write Tool — Strict Schema & Validation

## PURPOSE

This command enforces strict validation on ALL `write` tool invocations.
Every write operation MUST pass through this validation pipeline before
touching the filesystem.

## TOOL SCHEMA (STRICT)

The write tool MUST be invoked with this exact JSON schema:

```json
{
  "type": "object",
  "properties": {
    "filePath": {
      "type": "string",
      "minLength": 1,
      "description": "Absolute or project-relative path of the file to write"
    },
    "content": {
      "type": "string",
      "description": "Complete text content of the file"
    }
  },
  "required": ["filePath", "content"],
  "additionalProperties": false
}
```

## PROHIBITED PATTERNS (NEVER USE)

- `undefined` for filePath or content
- `null` for filePath or content
- Missing filePath
- Missing content
- Field named `path` instead of `filePath`
- Field named `filename` instead of `filePath`
- Field named `text`, `body`, `data` instead of `content`
- Partial tool-call from incomplete stream
- Any fallback to default/empty values when fields are absent

## VALIDATION PIPELINE (MANDATORY)

Every write MUST follow this exact sequence:

### Step 1 — Normalize Input

```
function normalizeWriteArgs(raw: unknown): { filePath: string; content: string } {
  if (!raw || typeof raw !== "object") {
    throw WRITE_VALIDATION_ERROR("write arguments must be an object");
  }

  const args = raw as Record<string, unknown>;

  if (typeof args.filePath !== "string" || args.filePath.length === 0) {
    throw WRITE_VALIDATION_ERROR(
      'Required argument "filePath" is missing or is not a non-empty string.'
    );
  }

  if (typeof args.content !== "string") {
    throw WRITE_VALIDATION_ERROR(
      'Required argument "content" is missing or is not a string.'
    );
  }

  return {
    filePath: args.filePath,
    content: args.content
  };
}
```

### Step 2 — Preflight Diagnostics

Before calling the filesystem backend, log:

```
WRITE_PREFLIGHT
  filePath_present=true/false
  filePath_type=string/other
  content_present=true/false
  content_type=string/other
  content_length=<number>
```

Do NOT log the full content (may contain secrets).

### Step 3 — Stream Completeness Check

Verify BEFORE executing write:

```
arguments_complete=true
filePath_complete=true
content_complete=true
```

If stream ended without finish reason:
- Do NOT execute write
- Return `INCOMPLETE_TOOL_CALL`
- Preserve diagnostic context
- Allow safe retry only after a new complete tool-call

### Step 4 — Execute Write

```
await writeFile(filePath, content, "utf8");
```

### Step 5 — Read-Back Verification

```
const written = await readFile(filePath, "utf8");

if (written !== content) {
  throw WRITE_VERIFICATION_ERROR(
    "write completed but read-back content differs"
  );
}
```

### Step 6 — Return Result

```json
{
  "ok": true,
  "filePath": "...",
  "bytes": 1234,
  "verified": true
}
```

## ERROR MESSAGES

Use structured errors — never expose low-level type errors.

### Missing filePath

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

### Missing content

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

### Both missing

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

### Write Not Executed (content not produced)

```
WRITE_NOT_EXECUTED:
content was not produced before write invocation.
```

### Incomplete Stream

```
INCOMPLETE_TOOL_CALL:
Stream ended without finish reason.
arguments_complete=false OR filePath_complete=false OR content_complete=false.
No write was executed.
Retry after receiving a complete tool-call.
```

### Read-Back Verification Failure

```
WRITE_VERIFICATION_ERROR:
write completed but read-back content differs from expected content.
filePath: <path>
expected_length: <n>
actual_length: <m>
```

## RETRY POLICY

1. Validate raw arguments.
2. If invalid, return structured validation error.
3. Reconstruct arguments from the source request.
4. Validate reconstructed arguments again.
5. Execute write only if both fields are valid strings.
6. Read the file back.
7. Verify that the written content matches expected content.

Maximum ONE automatic retry.
If the second payload is also invalid — STOP the operation.

### FORBIDDEN

- Infinite retry loops
- Retrying with the same undefined values
- Considering file written without read-back verification
- Executing write from incomplete stream buffer

## CALLER CONTRACT

Callers MUST use named-object invocation:

```
await write({
  filePath: generatedPath,
  content: generatedContent
});
```

NEVER:

```
await write(generatedPath, generatedContent);
```

if the tool expects an object.

Callers MUST ensure:
- filePath is a non-empty string
- content is a string (empty string is allowed for empty files)
- No undefined/null values are passed
- The tool is called only after async generation is complete

## TEST CASES (REFERENCE)

The following scenarios MUST be covered by regression tests:

1. Valid filePath and content → success
2. Missing filePath → structured error, no file created
3. Missing content → structured error, no file created
4. filePath = undefined → structured error
5. content = undefined → structured error
6. filePath = null → structured error
7. content = null → structured error
8. filePath = number → structured error
9. content = object → structured error
10. Unknown field "path" → structured error (additionalProperties)
11. Unknown field "text" → structured error (additionalProperties)
12. Empty filePath → structured error (minLength violation)
13. Empty content → allowed (valid empty file)
14. Write error → structured error, no partial state
15. Read-back verification failure → structured error
16. Retry after validation error → succeeds with corrected payload

## SUCCESS CRITERIA

- 0 calls to backend with undefined
- 0 files created with invalid arguments
- 100% read-back verification coverage
- Clear structured errors for all validation failures
- No infinite retry loops
- No "Response stream ended without finish reason" errors
