# TUI TestKit

A snapshot testing framework for TUI (Terminal User Interface) BASH scripts applications with full ANSI color support.

## Features

- **Snapshot Testing**: Capture output once, compare automatically on subsequent runs
- **ANSI Color Support**: Properly handles terminal escape sequences and colored output
- **Flexible Filtering**: Include/exclude tests using glob patterns or file paths
- **Debug Mode**: View real-time output while tests run
- **Dual Compatibility**: Works standalone or with TypedDevs bashunit framework
- **Smart Diffing**: Uses `diff` or `git diff` to show exact differences
- **Time Tracking**: Reports execution time for individual tests and full suite
- **Pattern Matching**: Support for glob patterns and literal file paths
- **Auto-creation**: Automatically creates snapshots for new tests

## Installation

Install via bpkg for use across multiple projects:

```bash
# Install the package
bpkg install pfaciana/tui-testkit

# Get dependencies
bpkg getdeps

# The test runner is available at:
./deps/tui-testkit/src/snapshot-testing.sh
```

## Quick Start

### 1. Create a Test File

Create a test file in your project's `tests/` directory (e.g., `tests/example.test.sh`):

```bash
#!/usr/bin/env bash

# Source the bashunit-compatible adapter
. "${BPKG_DEPS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../deps" && pwd)}/tui-testkit/src/bashunit-compatible.sh"

# Source your code to test
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../src/my-script.sh"

function test_basic_output() {
    set_test_title "Basic output test"
    
    # CRITICAL: Wrap with tee redirection for debug mode support
    assert_match_snapshot "$({
        echo "Hello, World!"
        my_function "test"
    } | tee >(cat >&2))"
}

# REQUIRED: Call run_tests at the end
run_tests
```

### 2. Run Your Tests

```bash
# Run all tests (creates snapshots on first run)
./deps/tui-testkit/src/snapshot-testing.sh .

# Run with debug output to see what's happening
./deps/tui-testkit/src/snapshot-testing.sh . -d

# Run specific test file
./deps/tui-testkit/src/snapshot-testing.sh . -i example*

# Update snapshots after intentional changes
./deps/tui-testkit/src/snapshot-testing.sh . -u
```

### 3. Review Snapshots

Snapshots are saved in `tests/__snapshots__/` as `.ansi.txt` files, by default:

```
tests/
├── example.test.sh
└── __snapshots__/
    └── example.ansi.txt
```

## Usage

### Command Line Options

```bash
snapshot-testing.sh [OPTIONS] [PROJECT_DIR]
```

**Arguments:**

- `PROJECT_DIR` - Path to project root (default: current directory)

**Options:**

- `-i, --include PATTERN` - Include only tests matching pattern (glob or file path)
- `-e, --exclude PATTERN` - Exclude tests matching pattern (glob or file path)
- `-u, --update` - Update snapshots for matched tests
- `-d, --debug` - Show test output while running
- `-t, --test-dir DIR` - Test directory (default: `tests`, relative to PROJECT_DIR)
- `-s, --snap-dir DIR` - Snapshot directory (default: `__snapshots__`, relative to test-dir)
- `-h, --help` - Show help message

### Examples

```bash
# Run all tests
./deps/tui-testkit/src/snapshot-testing.sh

# Run tests matching "colors"
./deps/tui-testkit/src/snapshot-testing.sh -i colors

# Run tests matching glob pattern
./deps/tui-testkit/src/snapshot-testing.sh -i table*

# Run specific test file (supports TAB completion)
./deps/tui-testkit/src/snapshot-testing.sh -i ./tests/colors.test.sh

# Update all snapshots except "fast" tests
./deps/tui-testkit/src/snapshot-testing.sh -e fast -u

# Run with debug output
./deps/tui-testkit/src/snapshot-testing.sh -d

# Use custom test directory
./deps/tui-testkit/src/snapshot-testing.sh -t my-tests

# Use absolute snapshot directory
./deps/tui-testkit/src/snapshot-testing.sh -s /tmp/snaps
```

## Writing Tests

### Test File Requirements

All test files must follow these requirements for compatibility:

#### 1. Source the bashunit-compatible adapter

Every test file must include this line at the top:

```bash
. "${BPKG_DEPS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../deps" && pwd)}/tui-testkit/src/bashunit-compatible.sh"
```

This provides compatibility with both tui-testkit and TypedDevs bashunit.

#### 2. Wrap snapshot assertions with tee redirection

**CRITICAL:** All snapshot assertions must use this pattern:

```bash
assert_match_snapshot "$({
    # Your test code here
} | tee >(cat >&2))"
```

**Why this is required:**

- Enables real-time output streaming during test execution
- Works with `-d` (debug mode) flag
- Allows direct execution for debugging: `./tests/your.test.sh`

#### 3. End file with run_tests call

Every test file must end with a `run_tests` call:

```bash
run_tests
```

**Custom header examples:**

```bash
# Simple header
run_tests -h "\n\n➤➤➤  {name}"

# Styled header (using tui-toolkit)
run_tests -h "$(print_header -b $'\033[0;31m\033[1m' -t $'\033[0;33m\033[1m' "{name}")\n"

# With delimiter between tests
run_tests -h "\n=== {name} ===\n" -d "---\n"
```

### Complete Test File Example

```bash
#!/usr/bin/env bash

# Source your code to test
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../src/table.sh"

# Source the bashunit-compatible adapter (REQUIRED)
. "${BPKG_DEPS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../deps" && pwd)}/tui-testkit/src/bashunit-compatible.sh"

function test_basic_table() {
    set_test_title "Basic table with headers"

    # CRITICAL: Wrap with tee redirection
    assert_match_snapshot "$({
        print_table_start
        print_table_headers "Name" "Age" "City"
        print_table_row "Alice" "25" "NYC"
        print_table_row "Bob" "30" "LA"
        print_table_end
    } | tee >(cat >&2))"
}

# REQUIRED: Call run_tests at the end
run_tests
```

### Test Function Naming

By default, tui-testkit runs all functions starting with `test_`:

```bash
function test_basic_case() { ... }      # ✓ Will run
function test_edge_case() { ... }       # ✓ Will run
function helper_function() { ... }      # ✗ Will not run
function setup() { ... }                # ✗ Will not run
```

You can customize the prefix:

```bash
run_tests -p "spec_"  # Run functions starting with "spec_"
```

### Setting Test Titles

Use `set_test_title` to provide descriptive names:

```bash
function test_basic_output() {
    set_test_title "Basic output with colors"
    # ... test code
}
```

If you don't call `set_test_title`, the function name (without prefix) is used as the title.

## Snapshot Management

### How Snapshots Work

1. **First Run**: When a test runs for the first time, tui-testkit creates a snapshot file
2. **Subsequent Runs**: Output is compared against the saved snapshot
3. **Pass**: If output matches, test passes ✓
4. **Fail**: If output differs, test fails ✗ and shows a diff

### Snapshot Files

Snapshots are stored as `.ansi.txt` files in the snapshot directory:

```
tests/
├── table.test.sh
├── header.test.sh
└── __snapshots__/
    ├── table.ansi.txt
    └── header.ansi.txt
```

The snapshot filename is derived from the test filename:

- `table.test.sh` → `table.ansi.txt`
- `my-feature.test.sh` → `my-feature.ansi.txt`

### Updating Snapshots

When you intentionally change output, update snapshots:

```bash
# Update all snapshots
./deps/tui-testkit/src/snapshot-testing.sh . -u

# Update specific test
./deps/tui-testkit/src/snapshot-testing.sh . -i table -u

# Update all except specific tests
./deps/tui-testkit/src/snapshot-testing.sh . -e fast -u
```

**Warning:** Only update snapshots when you've verified the new output is correct!

### Custom Snapshot Directory

```bash
# Relative to test directory
./deps/tui-testkit/src/snapshot-testing.sh . -s my-snapshots

# Absolute path
./deps/tui-testkit/src/snapshot-testing.sh . -s /tmp/snapshots
```

## Pattern Matching

### Glob Patterns

Match test files using glob patterns:

```bash
# Match all tests containing "color"
./deps/tui-testkit/src/snapshot-testing.sh . -i color

# Match all tests starting with "table"
./deps/tui-testkit/src/snapshot-testing.sh . -i table*

# Match all tests ending with "fast"
./deps/tui-testkit/src/snapshot-testing.sh . -i *fast

# Match tests with "color" or "table" in the name
./deps/tui-testkit/src/snapshot-testing.sh . -i *color* -i *table*
```

### Literal File Paths

Specify exact test files (supports TAB completion):

```bash
# Run specific test file
./deps/tui-testkit/src/snapshot-testing.sh . -i ./tests/table.base.test.sh

# Run multiple specific files
./deps/tui-testkit/src/snapshot-testing.sh . -i ./tests/table.test.sh -i ./tests/header.test.sh
```

### Excluding Tests

Exclude tests from running:

```bash
# Exclude slow tests
./deps/tui-testkit/src/snapshot-testing.sh . -e slow

# Exclude multiple patterns
./deps/tui-testkit/src/snapshot-testing.sh . -e slow -e experimental

# Combine include and exclude
./deps/tui-testkit/src/snapshot-testing.sh . -i table* -e *slow
```

## Debug Mode

Debug mode shows test output in real-time:

```bash
./deps/tui-testkit/src/snapshot-testing.sh . -d
```

**Benefits:**

- See output as tests run
- Identify which test is hanging or failing
- Verify ANSI colors render correctly
- Debug test logic interactively

**Note:** The `tee >(cat >&2)` pattern in assertions is required for debug mode to work.

## Compatible Direct Test Execution

Correctly setting up your test files allows you to run your tests directly for better debugging.

```bash
# Make test file executable
chmod +x tests/my-test.test.sh

# Run directly
./tests/my-test.test.sh
```

## Integration with BPKG Projects

### Adding to Your Project

If you're building a bpkg package, add tui-testkit as a dev dependency:

**bpkg.json:**

```json
{
	"name": "my-package",
	"version": "1.0.0",
	"dependencies-dev": {
		"tui-testkit": "0.1.0"
	},
	"commands": {
		"test": "./deps/tui-testkit/src/snapshot-testing.sh . $*"
	}
}
```

Then run tests with:

```bash
bpkg run test            # Run all tests
bpkg run test -d         # Debug mode
bpkg run test -i table*  # Specific tests
bpkg run test -u         # Update snapshots
```

### Creating a Test Runner Script

Create a `test.sh` script in your project root. The following shows an example of custom setup code prior to running tests. Since sleep has no effect on snapshots, this example makes it a `noop` to speed up the time it takes for the tests to run:

```bash
#!/usr/bin/env bash

# Disable sleep for faster tests (optional)
(
sleep() { :; };
export -f sleep;
"${BPKG_DEPS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/deps" && pwd)}/tui-testkit/src/snapshot-testing.sh" \
  "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" "$@"
unset -f sleep
)

exit $?
```

Make it executable:

```bash
chmod +x test.sh
```

Now you can run tests with:

```bash
./test.sh           # Run all tests
./test.sh -d        # Debug mode
./test.sh -i table  # Specific tests
./test.sh -u        # Update snapshots
```

## Bashunit Compatibility

The `bashunit-compatible.sh` adapter allows tests to work with both tui-testkit and TypedDevs bashunit.

### How Compatibility Works

The adapter provides these functions when bashunit is not present:

- `assert_match_snapshot()` - Captures output for snapshot comparison
- `assert_match_snapshot_ignore_colors()` - Captures output without ANSI codes
- `set_test_title()` - Sets the test title

When bashunit is detected (`BASHUNIT_VERSION` is set), these functions are provided by bashunit instead.

### Diff Output

When a test fails, tui-testkit shows the difference:

```bash
✗ table.alignment  142 ms
--- expected
+++ actual
@@ -1,3 +1,3 @@
 ┌──────┬──────┐
-│ Left │ Right│
+│ Left │Right │
 └──────┴──────┘
```

The diff uses:

1. `diff -u` if available (unified diff format)
2. `git diff --no-index` if git is available
3. Byte-level comparison as fallback

## Advanced Features

### Custom Test Directory

By default, tests are in `tests/`. Change this:

```bash
# Use "spec" directory instead
./deps/tui-testkit/src/snapshot-testing.sh . -t spec

# Use absolute path
./deps/tui-testkit/src/snapshot-testing.sh . -t /path/to/tests
```

### Environment Variables

tui-testkit sets these environment variables during test execution:

- `TERM` - Set to `xterm-256color` (default)
- `LC_ALL` - Set to `C.UTF-8` (default)
- `FORCE_COLOR` - Set to `1` (enables colors)
- `CLICOLOR_FORCE` - Set to `1` (enables colors)
- `TUI_TESTKIT_VERSION` - Version of tui-testkit

### Unit Testing

Snapshot tests can be used for unit testing as well, since it simply snapshots the output. Just have your unit test output some value and if that value changes, the snapshot match will fail.

### Interrupt Handling

Press `Ctrl+C` to interrupt test execution:

```
Running 10 test file(s)...

✓ test1  100 ms
✓ test2  95 ms
^C
Tests interrupted (2 passed, 0 failed, 8 skipped)
```

The exit code is `130` when interrupted.

## API Reference

### snapshot-testing.sh

Main test runner script.

**Usage:**

```bash
snapshot-testing.sh [OPTIONS] [PROJECT_DIR]
```

**Options:**

- `-i, --include PATTERN` - Include tests matching pattern
- `-e, --exclude PATTERN` - Exclude tests matching pattern
- `-u, --update` - Update snapshots
- `-d, --debug` - Show test output while running
- `-t, --test-dir DIR` - Test directory (default: `tests`)
- `-s, --snap-dir DIR` - Snapshot directory (default: `__snapshots__`)
- `-h, --help` - Show help message

**Exit Codes:**

- `0` - All tests passed
- `1` - One or more tests failed
- `130` - Tests interrupted (Ctrl+C)

### `run_tests` function

Execute all test functions.

```bash
run_tests [OPTIONS]
```

**Options:**

- `-h, --header TEMPLATE` - Header template (default: `\n=== {name} ===\n`)
- `-d, --delimiter STRING` - Delimiter between tests
- `-p, --prefix PREFIX` - Test functions prefix (default: `test_`)
- `-f, --filter PATTERN` - Test functions filter

**Template Variables:**

- `{name}` - Replaced with test function name (without prefix)
