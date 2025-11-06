#!/usr/bin/env bash

t0=$(date +%s%3N)

declare -g _TEST_TITLE=""
declare -ga _TEST_OUTPUTS=()

if [[ -z ${BASHUNIT_VERSION:-} ]]; then
	function assert_match_snapshot() { _TEST_OUTPUTS+=("${1-}"); }
	function assert_match_snapshot_ignore_colors () { _TEST_OUTPUTS+=("${1-}"); }
	function set_test_title() { printf "%b\n" "${_TEST_HEADER_TMPL//\{name\}/"$*"}"; }
fi

function _get_test_functions_in_order() {
	local prefix=${1:-test}
	local filter=${2:-}

	local function_names
	function_names=$(declare -F | awk '{print $3}')

	local filtered_functions=""

	for f in $function_names; do
		if [[ $f == ${prefix}*${filter}* ]]; then
	  		if [[ $filtered_functions == *" $f"* ]]; then
				return 1
	  		fi
	  		filtered_functions+=" $f"
		fi
	done

	if [[ -z "$filtered_functions" ]]; then
		echo ""
		return 0
	fi

	shopt -s extdebug
	# shellcheck disable=SC2086
	local test_functions
	test_functions=$(declare -F $filtered_functions | sort -k2 -n | awk '{print $1}')
	shopt -u extdebug

	echo "${test_functions# }"
}

function run_tests() {
	[[ -n ${BASHUNIT_VERSION:-} ]] && return 0

	local header="\n=== {name} ===\n"
	local delimiter=""
	local prefix="test_"
	local filter=""

	while (( $# )); do
		case "$1" in
			-d|--delimiter) delimiter="$2"; shift 2 ;;
			-h|--header) header="$2"; shift 2 ;;
			-p|--prefix) prefix="$2"; shift 2 ;;
			-f|--filter) filter="$2"; shift 2 ;;
			*) shift ;;
		esac
	done
	_TEST_HEADER_TMPL="$header"

	local f
	for f in $(_get_test_functions_in_order "$prefix" "$filter"); do
		_TEST_TITLE=""
		_TEST_OUTPUTS=()

		if ! declare -f "$f" | grep -q 'set_test_title'; then
			set_test_title "${f#${prefix}}"
		fi

		"$f"

		printf "\n"
		printf "%b" "$delimiter"
	done

	[[ -n ${TUI_TESTKIT_VERSION:-} ]] && return 0

	printf "%b" "\n\nTime taken: $(( $(date +%s%3N) - t0 )) ms\n\n\n"
}
