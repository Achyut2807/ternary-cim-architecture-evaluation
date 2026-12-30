#!/usr/bin/env bash
# Run in a fresh private directory. No compiled files are written to the source tree.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd -P)
sim=${1:-iverilog}
arch=${2:-all}
mode=${3:-all}
case "$sim" in
  iverilog) tools=(iverilog vvp) ;;
  vcs) tools=(vcs) ;;
  *) echo "Choose iverilog or vcs" >&2; exit 2 ;;
esac
case "$arch" in cim|conventional|all) ;; *) exit 2 ;; esac
case "$mode" in functional|mutation|all) ;; *) exit 2 ;; esac
for tool in "${tools[@]}"; do
  command -v "$tool" >/dev/null || { echo "Missing $tool" >&2; exit 127; }
done
work=$(mktemp -d "${TMPDIR:-/tmp}/ternary-test.XXXXXXXX")
echo "Private logs and binaries: $work"
run_case() (
  set -e
  local design=$1 test=$2 top vectors
  local -a files flags
  if [[ $design == cim ]]; then
    top=tb_imc
    vectors=2728
    files=(imc_top compute_column weight_memory mult_unit)
  else
    top=tb_conv
    vectors=467
    files=(conv_top conv_controller conv_mac conv_out_reg conv_weight_memory)
  fi
  local i
  for i in "${!files[@]}"; do files[i]="$root/rtl/$design/${files[i]}.v"; done
  files+=("$root/tb/$top.v")
  mkdir "$work/$design-$test"
  cd "$work/$design-$test"
  echo "Testing $design / $test at 3.5 ns"
  if [[ $sim == iverilog ]]; then
    flags=(-g2012 -s "$top" -DCLK_PERIOD=3.5)
    if [[ $test == mutation ]]; then flags+=(-DINJECT_BUG); fi
    iverilog "${flags[@]}" -o sim "${files[@]}" >build.log 2>&1
    vvp ./sim >run.log 2>&1
  else
    flags=(-full64 -sverilog -top "$top" +define+CLK_PERIOD=3.5)
    if [[ $test == mutation ]]; then flags+=(+define+INJECT_BUG); fi
    vcs "${flags[@]}" -o simv "${files[@]}" >build.log 2>&1
    ./simv >run.log 2>&1
  fi
  grep '^TB_RESULT:' run.log
  [[ $(grep -c '^TB_RESULT:' run.log) == 1 ]]
  if [[ $test == mutation ]]; then
    grep -q '^MISMATCH col ' run.log
    grep -Eq "^TB_RESULT: FAIL +\\([1-9][0-9]* errors in $vectors vectors\\)$" run.log
    echo "Mutation detected"
  else
    grep -Eq "^TB_RESULT: PASS +\\($vectors vectors x 16 columns, 0 errors\\)$" run.log
  fi
)
for design in cim conventional; do
  [[ $arch == all || $arch == "$design" ]] || continue
  for test in functional mutation; do
    [[ $mode == all || $mode == "$test" ]] || continue
    run_case "$design" "$test"
  done
done
echo "All requested checks passed."
