#!/usr/bin/env bash
set -uo pipefail

. "${BPKG_DEPS:-"$(cd "$(dirname "${BASH_SOURCE[0]}")/../deps" && pwd)"}/tui-toolkit/index.sh"

export TUI_TESTKIT_VERSION=$(cat "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/bpkg.json" | grep version | head -1 | awk -F: '{ print $2 }' | sed 's/[", ]//g')

show_usage() {
    cat << EOF
Usage: snapshot-testing.sh [OPTIONS] [PROJECT_DIR]

Snapshot testing framework for bash scripts.

Arguments:
  PROJECT_DIR            Path to project root (default: current directory)

Options:
  -i, --include PATTERN  Include only tests matching pattern (glob or file path)
  -e, --exclude PATTERN  Exclude tests matching pattern (glob or file path)
  -u, --update           Update snapshots for matched tests
  -d, --debug            Show test output while running
  -t, --test-dir DIR     Test directory (default: tests, relative to PROJECT_DIR)
  -s, --snap-dir DIR     Snapshot directory (default: __snapshots__, relative to test-dir)
  -h, --help             Show this help message

Examples:
  ./deps/tui-testkit/src/snapshot-testing.sh                            # Run all tests
  ./deps/tui-testkit/src/snapshot-testing.sh -i colors                  # Run tests matching "colors"
  ./deps/tui-testkit/src/snapshot-testing.sh -i "color*"                # Run tests matching glob pattern
  ./deps/tui-testkit/src/snapshot-testing.sh -i ./tests/colors.test.sh  # Run specific test file (TAB completion)
  ./deps/tui-testkit/src/snapshot-testing.sh -e fast -u                 # Update all except fast tests
  ./deps/tui-testkit/src/snapshot-testing.sh -d                         # Run with debug output
  ./deps/tui-testkit/src/snapshot-testing.sh -t my-tests                # Use custom test directory
  ./deps/tui-testkit/src/snapshot-testing.sh -s /tmp/snaps              # Use absolute snapshot directory

EOF
}

normalize_output() {
    local content="$1"
    content="${content//$'\r'/}"
    printf '%s' "$content"
}

is_literal_path() {
    local pattern="$1"
    [[ "$pattern" == *".sh" && "$pattern" == *"/tests/"* ]]
}

matches_pattern() {
    local file="$1"
    local pattern="$2"
    local basename="${file##*/}"
    local name="${basename%.test.sh}"

    if is_literal_path "$pattern"; then
        local normalized_pattern
        normalized_pattern="$(cd "$(dirname "$pattern")" 2>/dev/null && pwd)/$(basename "$pattern")" || normalized_pattern="$pattern"
        [[ "$file" == "$normalized_pattern" ]]
    else
        shopt -s extglob nullglob
        case "$name" in
            $pattern) return 0 ;;
            *) return 1 ;;
        esac
    fi
}

should_run_test() {
    local file="$1"
    local has_includes="$2"
    local has_excludes="$3"
    shift 3
    local -a includes=()
    local -a excludes=()

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --include) includes+=("$2"); shift 2 ;;
            --exclude) excludes+=("$2"); shift 2 ;;
            *) shift ;;
        esac
    done

    if [[ "$has_includes" == "true" ]]; then
        local matched=false
        for pattern in "${includes[@]}"; do
            if matches_pattern "$file" "$pattern"; then
                matched=true
                break
            fi
        done
        [[ "$matched" == "false" ]] && return 1
    fi

    if [[ "$has_excludes" == "true" ]]; then
        for pattern in "${excludes[@]}"; do
            if matches_pattern "$file" "$pattern"; then
                return 1
            fi
        done
    fi

    return 0
}

run_snapshot_test() {
    local test_file="$1"
    local snapshot_file="$2"
    local update_mode="$3"
    local debug_mode="$4"

    local basename="${test_file##*/}"
    local name="${basename%.test.sh}"

    export TERM="${TERM:-xterm-256color}"
    export LC_ALL="${LC_ALL:-C.UTF-8}"
    export FORCE_COLOR="${FORCE_COLOR:-1}"
    export CLICOLOR_FORCE="${CLICOLOR_FORCE:-1}"

    local tmp_file
    tmp_file="$(mktemp)"
    trap "rm -f '$tmp_file'" RETURN

	local t1
	t1=$(date +%s%3N)
    if [[ "$debug_mode" == "true" ]]; then
        bash "$test_file" 2>&1 | tee "$tmp_file" || true
    else
        bash "$test_file" >"$tmp_file" 2>&1 || true
    fi
    local time_taken
    time_taken="$(( $(date +%s%3N) - t1 )) ms"

    name+=$'  \033[0;37m'"$time_taken"

    local output
    output="$(cat "$tmp_file")"
    output="$(normalize_output "$output")"
    printf '%s' "$output" > "$tmp_file"

    if [[ "$update_mode" == "true" || ! -f "$snapshot_file" ]]; then
        mkdir -p "$(dirname "$snapshot_file")"
        printf '%s' "$output" > "$snapshot_file"
        if [[ "$update_mode" == "true" ]]; then
            print_warn "$name" "UPDATED"
        else
            print_inform "$name" "CREATED"
        fi
        return 0
    fi

    local snapshot
    snapshot="$(cat "$snapshot_file")"

    if [[ "$snapshot" == "$output" ]]; then
        print_pass "$name"
        return 0
    fi

    print_fail "$name"

    if command -v diff >/dev/null 2>&1; then
        diff -u --label "expected" --label "actual" "$snapshot_file" "$tmp_file" || true
    elif command -v git >/dev/null 2>&1; then
        git diff --no-index -- "$snapshot_file" "$tmp_file" || true
    else
        local i=0
        local max="${#snapshot}"
        (( ${#output} < max )) && max="${#output}"
        while (( i < max )) && [[ "${snapshot:i:1}" == "${output:i:1}" ]]; do
            ((i++))
        done
        echo "First difference at byte: $i"
        echo "--- expected"; printf '%q\n' "${snapshot:i:64}"
        echo "+++ actual  "; printf '%q\n' "${output:i:64}"
    fi

    return 1
}

main() {
	local t0
	t0=$(date +%s%3N)

    local project_dir="."
    local update_mode=false
    local debug_mode=false
    local -a includes=()
    local -a excludes=()
    local has_includes=false
    local has_excludes=false
    local interrupted=false
    local test_dir_arg="tests"
    local snapshot_dir_arg="__snapshots__"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help)
                show_usage
                exit 0
                ;;
            -i|--include)
                includes+=("$2")
                has_includes=true
                shift 2
                ;;
            -e|--exclude)
                excludes+=("$2")
                has_excludes=true
                shift 2
                ;;
            -u|--update)
                update_mode=true
                shift
                ;;
            -d|--debug)
                debug_mode=true
                shift
                ;;
            -t|--test-dir)
                test_dir_arg="$2"
                shift 2
                ;;
            -s|--snap-dir)
                snapshot_dir_arg="$2"
                shift 2
                ;;
            -*)
                echo "Unknown option: $1" >&2
                show_usage
                exit 2
                ;;
            *)
                project_dir="$1"
                shift
                ;;
        esac
    done

    project_dir="$(cd "$project_dir" && pwd)"

    local test_dir
    [[ "$test_dir_arg" = /* ]] && test_dir="$test_dir_arg" || test_dir="$project_dir/$test_dir_arg"

    local snapshot_dir
    [[ "$snapshot_dir_arg" = /* ]] && snapshot_dir="$snapshot_dir_arg" || snapshot_dir="$test_dir/$snapshot_dir_arg"

    if [[ ! -d "$test_dir" ]]; then
        print_error "Test directory not found: $test_dir"
        exit 1
    fi

    local -a test_files=()

    # If includes are specified, search all .sh files; otherwise only *.test.sh
    if [[ "$has_includes" == "true" ]]; then
        while IFS= read -r -d '' file; do
            test_files+=("$file")
        done < <(find "$test_dir" -maxdepth 1 -name "*.sh" -type f -print0 | sort -z)
    else
        while IFS= read -r -d '' file; do
            test_files+=("$file")
        done < <(find "$test_dir" -maxdepth 1 -name "*.test.sh" -type f -print0 | sort -z)
    fi

    if [[ ${#test_files[@]} -eq 0 ]]; then
        print_warn "No test files found in $test_dir"
        exit 0
    fi

    local -a filtered_tests=()
    for test_file in "${test_files[@]}"; do
        # Exclude .unit.test.sh files by default ONLY when no includes are specified
        if [[ "$test_file" == *.unit.test.sh && "$has_includes" == "false" ]]; then
            continue
        fi

        local args=()
        for inc in "${includes[@]}"; do
            args+=(--include "$inc")
        done
        for exc in "${excludes[@]}"; do
            args+=(--exclude "$exc")
        done

        if should_run_test "$test_file" "$has_includes" "$has_excludes" "${args[@]}"; then
            filtered_tests+=("$test_file")
        fi
    done

    if [[ ${#filtered_tests[@]} -eq 0 ]]; then
        print_warn "No tests matched the specified filters"
        exit 0
    fi

    local total=${#filtered_tests[@]}
    local passed=0
    local failed=0

    handle_interrupt() {
        interrupted=true
    }
    trap handle_interrupt INT

    echo ""
    print_step "Running $total test file(s)..."
    echo ""

    for test_file in "${filtered_tests[@]}"; do
        if [[ "$interrupted" == "true" ]]; then
            break
        fi

        local basename="${test_file##*/}"
        local snapshot_name="${basename%.test.sh}.ansi.txt"
        local snapshot_file="$snapshot_dir/$snapshot_name"

        if run_snapshot_test "$test_file" "$snapshot_file" "$update_mode" "$debug_mode"; then
            ((passed++))
        else
            ((failed++))
        fi
    done

	printf "%b" "\n\nTime taken: $(( $(date +%s%3N) - t0 )) ms\n\n"

    trap - INT

    echo ""
    if [[ "$interrupted" == "true" ]]; then
        print_error "Tests interrupted ($passed passed, $failed failed, $((total - passed - failed)) skipped)"
        printf '\033[0m\n'
        exit 130
    elif [[ $failed -eq 0 ]]; then
        print_finish "All tests passed ($passed/$total)"
        printf '\033[0m\n'
        exit 0
    else
        print_error "Tests failed: $failed, passed: $passed, total: $total"
        printf '\033[0m\n'
        exit 1
    fi
}

cleanup() {
    printf '\033[0m'
    stty sane 2>/dev/null || true
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    trap cleanup EXIT INT TERM
    main "$@"
fi

