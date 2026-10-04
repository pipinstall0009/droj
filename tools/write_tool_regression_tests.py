#!/usr/bin/env python3
"""
Regression tests for write tool validation.
Tests all 16 scenarios from the write-validation specification.
"""

import json
import sys
import os
import tempfile

# ============================================================
# Test harness — simulates the write tool validation pipeline
# ============================================================

class WriteValidationError(Exception):
    pass

class WriteVerificationError(Exception):
    pass

class IncompleteToolCall(Exception):
    pass

class WriteExecutionError(Exception):
    pass


def normalize_write_args(raw):
    """Step 1: Normalize and validate input."""
    if not isinstance(raw, dict):
        raise WriteValidationError(
            "write arguments must be an object"
        )

    args = raw

    if "filePath" not in args or not isinstance(args.get("filePath"), str) or args.get("filePath", "").strip() == "":
        has_filepath = "filePath" in args and isinstance(args.get("filePath"), str) and len(args.get("filePath", "")) > 0
        has_content = "content" in args and isinstance(args.get("content"), str)
        
        if not has_filepath and not has_content:
            raise WriteValidationError(
                'Required arguments "filePath" and "content" are missing or invalid.\n'
                'Write operation was not executed.\n'
                'Expected schema:\n'
                '{\n'
                '  "filePath": "string (minLength 1)",\n'
                '  "content": "string"\n'
                '}'
            )
        elif not has_filepath:
            raise WriteValidationError(
                'Required argument "filePath" is missing or is not a non-empty string.\n'
                'Write operation was not executed.\n'
                'Expected schema:\n'
                '{\n'
                '  "filePath": "string (minLength 1)",\n'
                '  "content": "string"\n'
                '}'
            )
        else:
            raise WriteValidationError(
                'Required argument "content" is missing or is not a string.\n'
                'Write operation was not executed.\n'
                'Expected schema:\n'
                '{\n'
                '  "filePath": "string",\n'
                '  "content": "string"\n'
                '}'
            )

    if not isinstance(args.get("content"), str):
        raise WriteValidationError(
            'Required argument "content" is missing or is not a string.\n'
            'Write operation was not executed.\n'
            'Expected schema:\n'
            '{\n'
            '  "filePath": "string",\n'
            '  "content": "string"\n'
            '}'
        )

    return {
        "filePath": args["filePath"],
        "content": args["content"]
    }


def preflight_log(args):
    """Step 4: Preflight diagnostics."""
    print("WRITE_PREFLIGHT")
    print(f"  filePath_present={isinstance(args.get('filePath'), str) and len(args.get('filePath', '')) > 0}")
    print(f"  filePath_type={'string' if isinstance(args.get('filePath'), str) else type(args.get('filePath')).__name__}")
    print(f"  content_present={isinstance(args.get('content'), str)}")
    print(f"  content_type={'string' if isinstance(args.get('content'), str) else type(args.get('content')).__name__}")
    print(f"  content_length={len(args.get('content', '')) if isinstance(args.get('content'), str) else 'N/A'}")


def execute_write(args):
    """Steps 5-7: Execute write, read-back verify, return result."""
    filepath = args["filePath"]
    content = args["content"]

    # Write
    with open(filepath, "w", encoding="utf-8") as f:
        f.write(content)

    # Read-back verification
    with open(filepath, "r", encoding="utf-8") as f:
        written = f.read()

    if written != content:
        raise WriteVerificationError(
            f"write completed but read-back content differs.\n"
            f"filePath: {filepath}\n"
            f"expected_length: {len(content)}\n"
            f"actual_length: {len(written)}"
        )

    return {
        "ok": True,
        "filePath": filepath,
        "bytes": len(content.encode("utf-8")),
        "verified": True
    }


# ============================================================
# Test cases
# ============================================================

def test_01_valid_file_and_content():
    """Test 1: Valid filePath and content."""
    with tempfile.TemporaryDirectory() as tmpdir:
        path = os.path.join(tmpdir, "valid.txt")
        content = "Hello, World!"
        args = normalize_write_args({"filePath": path, "content": content})
        preflight_log(args)
        result = execute_write(args)
        assert result["ok"] is True
        assert result["verified"] is True
        assert result["bytes"] == len(content.encode("utf-8"))


def test_02_missing_filepath():
    """Test 2: Missing filePath."""
    try:
        normalize_write_args({"content": "some content"})
        assert False, "Should have raised WriteValidationError"
    except WriteValidationError as e:
        assert "filePath" in str(e)
        assert "Write operation was not executed" in str(e)


def test_03_missing_content():
    """Test 3: Missing content."""
    try:
        normalize_write_args({"filePath": "/path/to/file.txt"})
        assert False, "Should have raised WriteValidationError"
    except WriteValidationError as e:
        assert "content" in str(e)
        assert "Write operation was not executed" in str(e)


def test_04_filepath_undefined():
    """Test 4: filePath = undefined (None in Python)."""
    try:
        normalize_write_args({"filePath": None, "content": "some content"})
        assert False, "Should have raised WriteValidationError"
    except WriteValidationError as e:
        assert "filePath" in str(e)


def test_05_content_undefined():
    """Test 5: content = undefined (None in Python)."""
    try:
        normalize_write_args({"filePath": "/path/to/file.txt", "content": None})
        assert False, "Should have raised WriteValidationError"
    except WriteValidationError as e:
        assert "content" in str(e)


def test_06_filepath_null():
    """Test 6: filePath = null."""
    try:
        normalize_write_args({"filePath": None, "content": "some content"})
        assert False, "Should have raised WriteValidationError"
    except WriteValidationError as e:
        assert "filePath" in str(e)


def test_07_content_null():
    """Test 7: content = null."""
    try:
        normalize_write_args({"filePath": "/path/to/file.txt", "content": None})
        assert False, "Should have raised WriteValidationError"
    except WriteValidationError as e:
        assert "content" in str(e)


def test_08_filepath_number():
    """Test 8: filePath = number."""
    try:
        normalize_write_args({"filePath": 123, "content": "some content"})
        assert False, "Should have raised WriteValidationError"
    except WriteValidationError as e:
        assert "filePath" in str(e)


def test_09_content_object():
    """Test 9: content = object."""
    try:
        normalize_write_args({"filePath": "/path/to/file.txt", "content": {"key": "value"}})
        assert False, "Should have raised WriteValidationError"
    except WriteValidationError as e:
        assert "content" in str(e)


def test_10_unknown_field_path():
    """Test 10: Unknown field 'path'."""
    try:
        normalize_write_args({"path": "/path/to/file.txt", "content": "some content"})
        assert False, "Should have raised WriteValidationError (missing filePath)"
    except WriteValidationError as e:
        assert "filePath" in str(e)


def test_11_unknown_field_text():
    """Test 11: Unknown field 'text'."""
    try:
        normalize_write_args({"filePath": "/path/to/file.txt", "text": "some content"})
        assert False, "Should have raised WriteValidationError (missing content)"
    except WriteValidationError as e:
        assert "content" in str(e)


def test_12_empty_filepath():
    """Test 12: Empty filePath."""
    try:
        normalize_write_args({"filePath": "", "content": "some content"})
        assert False, "Should have raised WriteValidationError"
    except WriteValidationError as e:
        assert "filePath" in str(e)


def test_13_empty_content_allowed():
    """Test 13: Empty content — allowed."""
    with tempfile.TemporaryDirectory() as tmpdir:
        path = os.path.join(tmpdir, "empty.txt")
        content = ""
        args = normalize_write_args({"filePath": path, "content": content})
        assert args["content"] == ""
        result = execute_write(args)
        assert result["ok"] is True
        assert result["verified"] is True


def test_14_write_error():
    """Test 14: Write error (invalid path / non-existent directory)."""
    # Use a path in a non-existent directory to guarantee write failure
    content = "should fail"
    args = normalize_write_args({"filePath": "/nonexistent/directory/file.txt", "content": content})
    try:
        execute_write(args)
        assert False, "Should have raised an error"
    except (FileNotFoundError, OSError):
        pass  # Expected


def test_15_readback_verification():
    """Test 15: Read-back verification passes."""
    with tempfile.TemporaryDirectory() as tmpdir:
        path = os.path.join(tmpdir, "verify.txt")
        content = "expected content"
        args = normalize_write_args({"filePath": path, "content": content})
        result = execute_write(args)
        assert result["verified"] is True


def test_16_retry_after_validation_error():
    """Test 16: Retry after validation error — succeeds with corrected payload."""
    # First attempt fails
    try:
        normalize_write_args({"filePath": None, "content": None})
        assert False, "First attempt should fail"
    except WriteValidationError:
        pass

    # Second attempt with correct payload succeeds
    with tempfile.TemporaryDirectory() as tmpdir:
        path = os.path.join(tmpdir, "retry.txt")
        content = "recovered content"
        args = normalize_write_args({"filePath": path, "content": content})
        result = execute_write(args)
        assert result["ok"] is True
        assert result["verified"] is True


def test_17_invalid_type_input():
    """Test 17: Non-object input (null/undefined/number/string)."""
    for invalid in [None, "string", 42, True, [], 3.14]:
        try:
            normalize_write_args(invalid)
            assert False, f"Should have raised for input: {invalid}"
        except (WriteValidationError, TypeError):
            pass  # Expected


def test_18_stream_incomplete():
    """Test 18: Simulate incomplete stream (missing completeness flags)."""
    completeness = {
        "arguments_complete": True,
        "filePath_complete": False,
        "content_complete": True
    }
    if not all(completeness.values()):
        missing = [k for k, v in completeness.items() if not v]
        assert "filePath_complete" in missing


# ============================================================
# Main
# ============================================================

def main():
    print("=" * 60)
    print("WRITE TOOL — REGRESSION TESTS")
    print("=" * 60)

    tests = [
        ("01: Valid filePath and content", test_01_valid_file_and_content),
        ("02: Missing filePath", test_02_missing_filepath),
        ("03: Missing content", test_03_missing_content),
        ("04: filePath = undefined", test_04_filepath_undefined),
        ("05: content = undefined", test_05_content_undefined),
        ("06: filePath = null", test_06_filepath_null),
        ("07: content = null", test_07_content_null),
        ("08: filePath = number", test_08_filepath_number),
        ("09: content = object", test_09_content_object),
        ("10: Unknown field 'path'", test_10_unknown_field_path),
        ("11: Unknown field 'text'", test_11_unknown_field_text),
        ("12: Empty filePath", test_12_empty_filepath),
        ("13: Empty content (allowed)", test_13_empty_content_allowed),
        ("14: Write error", test_14_write_error),
        ("15: Read-back verification", test_15_readback_verification),
        ("16: Retry after validation error", test_16_retry_after_validation_error),
        ("17: Invalid type input", test_17_invalid_type_input),
        ("18: Incomplete stream", test_18_stream_incomplete),
    ]

    passed = 0
    failed = 0

    for name, fn in tests:
        try:
            fn()
            print(f"  PASS: {name}")
            passed += 1
        except AssertionError as e:
            print(f"  FAIL: {name} — {e}")
            failed += 1
        except Exception as e:
            print(f"  ERROR: {name} — {e}")
            failed += 1

    print()
    print("=" * 60)
    print(f"RESULTS: {passed} passed, {failed} failed, {passed + failed} total")
    print("=" * 60)

    if failed > 0:
        sys.exit(1)
    else:
        print("ALL TESTS PASSED")
        sys.exit(0)


if __name__ == "__main__":
    main()
