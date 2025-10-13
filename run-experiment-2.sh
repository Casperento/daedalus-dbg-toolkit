#!/usr/bin/env bash
#
# Run the experiment for -Os and the combination of Daedalus, IROutliner, and func-merging
#

# Default values
WORKERS=10
TIMEOUT=120
VENV="$HOME/src/github/daedalus-dbg-toolkit/venv"
LLVM_PROJECT="$HOME/src/github/llvm-project"
LLVM_TEST_SUITE="$HOME/src/github/llvm-test-suite"
DAEDALUS="$HOME/src/github/Daedalus"
DAEDALUS_BRANCH="main"
ERRORS_DBG="$HOME/src/github/daedalus-dbg-toolkit"
LIT_RESULTS="$HOME/lit-results"

# Argument parsing
print_usage() {
  echo "Usage: $0 [options]"
  echo "  -w, --workers <n>        Number of parallel workers (default: 10)"
  echo "  -t, --timeout <n>        Timeout to set for LIT (default 120)"
  echo "      --venv <path>        Path to Python virtual environment (default: $VENV)"
  echo "      --llvm-project <path>    Path to LLVM project (default: $LLVM_PROJECT)"
  echo "      --llvm-test-suite <path> Path to LLVM test suite (default: $LLVM_TEST_SUITE)"
  echo "      --daedalus <path>        Path to Daedalus project (default: $DAEDALUS)"
  echo "      --daedalus-branch <branchname>       Branch name for Daedalus (default: main)"
  echo "      --errors-dbg <path>      Directory for LIT log output (default: $ERRORS_DBG)"
  echo "      --lit-results <path>     Directory for LIT results JSON (default: $LIT_RESULTS)"
  echo "  -h, --help              Show this help message"
}

declare -a _ARRAY=()
swap_elements() {
  local idx1=$1
  local idx2=$2
  local temp=${_ARRAY[$idx1]}
  _ARRAY[$idx1]=${_ARRAY[$idx2]}
  _ARRAY[$idx2]=$temp
}

generate_permutations() {
  local k=$1
  local N=$2
  local i

  if [[ "$k" -eq "$N" ]]; then
    # echo "${_ARRAY[@]}"
    SELECTED_PASSES=$(
      IFS=','
      echo "${_ARRAY[*]}"
    )
    SELECTED_PASSES_STR=$(
      IFS='-'
      echo "${_ARRAY[*]}"
    )
    echo -e "\nRunning experiment with passes: $SELECTED_PASSES\n"
    
    # Setup and running
    ./gen_combination.sh -b "$DAEDALUS_BRANCH" -u -c --max-slice-params 1 --max-slice-size 20 --max-slice-users 10 \
      -w "$WORKERS" -t "$TIMEOUT" \
      --llvm-project "$LLVM_PROJECT" \
      --llvm-test-suite "$LLVM_TEST_SUITE" \
      --daedalus "$DAEDALUS" \
      --errors-dbg "$ERRORS_DBG" \
      --lit-results "$LIT_RESULTS" \
      --selected-passes "$SELECTED_PASSES"
    
    # Comparison report generation
    python "$LLVM_TEST_SUITE/utils/compare.py" \
      --full --nodiff \
      -m instcount \
      -m size..text \
      -m exec_time \
      -m compile_time \
      "$LIT_RESULTS/baseline.json" \
      "$LIT_RESULTS/$SELECTED_PASSES_STR.json" > "comp-Os-$SELECTED_PASSES_STR.txt"
    printf "Comparison report generated: %s\n" "$(realpath "comp-Os-$SELECTED_PASSES_STR.txt")"

    return
  fi

  for (( i=k; i<N; i++)); do
    swap_elements "$k" "$i"
    generate_permutations $((k + 1)) "$N"
    swap_elements "$k" "$i"
  done
}

ARGS=$(getopt -o w:t:h --long workers:,timeout:,venv:,llvm-project:,daedalus-branch:,llvm-test-suite:,daedalus:,errors-dbg:,lit-results:,help -n "$0" -- "$@")
if [ $? -ne 0 ]; then
  print_usage
  exit 1
fi
eval set -- "$ARGS"
while true; do
  case "$1" in
  -w | --workers)
    WORKERS="$2"
    shift 2
    ;;
  -t | --timeout)
    TIMEOUT="$2"
    shift 2
    ;;
  --venv)
    VENV="$2"
    shift 2
    ;;
  --llvm-project)
    LLVM_PROJECT="$2"
    shift 2
    ;;
  --daedalus-branch)
    DAEDALUS_BRANCH="$2"
    shift 2
    ;;
  --llvm-test-suite)
    LLVM_TEST_SUITE="$2"
    shift 2
    ;;
  --daedalus)
    DAEDALUS="$2"
    shift 2
    ;;
  --errors-dbg)
    ERRORS_DBG="$2"
    shift 2
    ;;
  --lit-results)
    LIT_RESULTS="$2"
    shift 2
    ;;
  -h | --help)
    print_usage
    exit 0
    ;;
  --)
    shift
    break
    ;;
  *)
    echo "Unknown option: $1"
    print_usage
    exit 1
    ;;
  esac
done

# Activate python venv only if VENV is set and non-empty
if [ -n "$VENV" ]; then
  if [ -f "$VENV/bin/activate" ]; then
    source "$VENV/bin/activate"
  else
    echo "Warning: Python virtual environment activation script not found at $VENV/bin/activate. Skipping venv activation."
  fi
else
  echo "VENV variable not set. Skipping venv activation."
fi

# Os baseline setup and running
./gen_baseline.sh -c -w "$WORKERS" -t "$TIMEOUT" \
  --llvm-test-suite "$LLVM_TEST_SUITE" \
  --lit-results "$LIT_RESULTS"

PASSES="daedalus,func-merging,iroutliner"
IFS=','
read -ra SEL_PASSES <<< "$PASSES"
_ARRAY=("${SEL_PASSES[@]}")
ARRAY_SIZE=${#_ARRAY[@]}

generate_permutations 0 "$ARRAY_SIZE"
