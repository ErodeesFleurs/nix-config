#!/usr/bin/env bash
# Internal entry point: the worker holds the checkout lock and has verified its cgroup.
set -euo pipefail
umask 077
ulimit -c 0

inside=false
if [[ ${1-} == --in-dev-shell ]]; then inside=true; shift; fi
[[ $# == 2 && $2 == /* && -d $2 ]] || exit 64
mode=$1 run=$2 tree=$PWD/build/native
case $mode in dev|assets|gui) ;; *) exit 64 ;; esac

die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# Drain to EOF even after hitting the limit: head alone would SIGPIPE Ninja/Nix.
# Keep the beginning immediately available and the final diagnostics on completion.
bounded_log() {
  python3 -c '
import sys
limit = 512 * 1024
remaining, total, tail = limit, 0, bytearray()
with open(sys.argv[1], "xb", buffering=0) as log:
    while data := sys.stdin.buffer.read1(65536):
        total += len(data)
        if remaining:
            n = min(remaining, len(data))
            log.write(data[:n]); remaining -= n; data = data[n:]
        tail.extend(data)
        if len(tail) > limit:
            del tail[:len(tail) - limit]
    if total > 2 * limit:
        log.write(f"\n... {total - 2 * limit} log bytes omitted ...\n".encode())
    log.write(tail)
' "$1"
}

stage() {
  local name=$1 rc
  local -a status
  shift
  printf 'starting %s (%s/%s.log)\n' "$name" "$run" "$name"
  printf '%s\tstart\n' "$name" >> "$run/stages.tsv"
  set +e
  (set -e; "$@") 2>&1 | bounded_log "$run/$name.log"
  status=("${PIPESTATUS[@]}")
  set -e
  rc=${status[0]}; if ((rc == 0)); then rc=${status[1]}; fi
  printf '%s\texit\t%d\n' "$name" "$rc" >> "$run/stages.tsv"
  printf '%s: exit %d\n' "$name" "$rc"
  return "$rc"
}

preflight() {
  if [[ $mode == dev ]]; then
    echo 'NoAssets only; display and owned-asset coverage are not requested.'
    return
  fi
  if [[ $mode == assets || -n ${ASTERBOUND_ASSETS:-} ]]; then
    [[ ${ASTERBOUND_ASSETS:-} == /* && -f $ASTERBOUND_ASSETS/packed.pak && -r $ASTERBOUND_ASSETS/packed.pak ]] ||
      die 'owned assets required: ASTERBOUND_ASSETS must be an absolute directory with a readable packed.pak'
  else
    echo 'Renderer only; no owned assets configured, so frontend coverage is not requested.'
  fi
  [[ -r scripts/ci/linux/with-test-display.py ]] || die 'checkout lacks isolated test display launcher'
  command -v Xvfb || die 'Xvfb is missing from the service PATH'
}

# The checkout's locked dev shell supplies the client's Mesa and validation
# layers. The host supplies Xvfb, not the driver's libc or loader environment.
vulkan_preflight() {
  local icd
  [[ -d ${ASTERBOUND_MESA_LIB:?missing dev-shell Mesa library directory} ]] || die 'invalid Mesa library directory'
  [[ -r ${ASTERBOUND_TEST_VK_LAYER_PATH:?missing dev-shell Vulkan layers}/VkLayer_khronos_validation.json ]] ||
    die 'missing Khronos validation layer'
  for icd in "$ASTERBOUND_MESA_LIB"/../share/vulkan/icd.d/lvp_icd*.json; do
    [[ -r $icd ]] || die 'missing or unreadable lavapipe ICD'
  done
}

if ! $inside; then
  stage prerequisites preflight
  stage nix-develop nix develop --no-update-lock-file --no-write-lock-file --max-jobs 1 --cores 8 .#default \
    -c bash "$0" --in-dev-shell "$mode" "$run"
  exit 0
fi

if [[ $mode != dev ]]; then stage vulkan-prerequisites vulkan_preflight; fi

# Compiler lookup by name in an old cache is not proof of ABI compatibility.
# The worker holds the workspace lock across rotation and the subsequent build.
prepare_tree() {
  local key=$1 marker=$tree/.asterbound-native-env previous archive tracked
  if [[ -e $marker || -L $marker ]]; then
    [[ -f $marker && -O $marker && ! -L $marker ]] || die 'invalid native environment marker'
    previous=$(<"$marker")
    [[ $previous =~ ^[[:xdigit:]]{64}'  -'$ ]] || die 'unrecognized native environment marker'
    if [[ $previous != "$key" ]]; then
      tracked=$(git ls-files -- build/native dist)
      [[ -z $tracked ]] || die 'refusing to archive tracked outputs'
      archive=$(mktemp -d -- "${PWD%/*}/native-archive.XXXXXXXX")
      printf 'environment changed: archiving outputs in %s\n' "$archive"
      # Move the tree with its marker last. An interruption cannot leave an old
      # dist next to a freshly marked tree. Never copy across filesystems.
      if [[ -d dist ]]; then mv --no-copy -T -- dist "$archive/dist"; fi
      mv --no-copy -T -- "$tree" "$archive/build-native"
    fi
  fi
  if [[ ! -f $marker ]]; then
    mkdir -p -- "$tree"
    [[ -z $(find "$tree" -mindepth 1 -print -quit) ]] || die 'refusing to reuse an unmarked build/native; archive it while idle'
    printf '%s\n' "$key" > "$marker.tmp" && mv -T "$marker.tmp" "$marker"
  fi
}

configure() {
  local cc cxx ninja cmake commit key
  cc=$(command -v clang); cxx=$(command -v clang++); ninja=$(command -v ninja); cmake=$(command -v cmake)
  commit=$(git rev-parse --verify HEAD)
  key=$(printf '%s\0' "$cc" "$cxx" "$ninja" "$cmake" "${XCLANG_ROOT:?}" "${FETCHCONTENT_SOURCE_DIR_STAR_LUA:?}" \
    "${ASTERBOUND_BUILD_RPATH:?}" "${CMAKE_PREFIX_PATH-}" "${NIX_CFLAGS_COMPILE-}" "${NIX_LDFLAGS-}" | sha256sum)
  prepare_tree "$key"
  printf 'commit=%s\ncompiler=%s\nsdk=%s\n' "$commit" "$cxx" "$XCLANG_ROOT"
  "$cmake" -S source -B "$tree" -G Ninja \
    -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_C_COMPILER="$cc" -DCMAKE_CXX_COMPILER="$cxx" \
    -DBUILD_TESTING=ON -DSTAR_BUILD_GUI=ON -DSTAR_BUILD_BENCHMARKS=OFF -DSTAR_LINK_JOBS=1 \
    -DSTAR_SOURCE_IDENTIFIER="$commit" -DSTAR_TEST_ASSETS:PATH= \
    -DFETCHCONTENT_SOURCE_DIR_STAR_LUA="$FETCHCONTENT_SOURCE_DIR_STAR_LUA" \
    -DCMAKE_BUILD_RPATH="$ASTERBOUND_BUILD_RPATH" \
    -DCMAKE_EXE_LINKER_FLAGS="${LDFLAGS:-} -Wl,--threads=8,--thinlto-jobs=8"
}

export CMAKE_BUILD_PARALLEL_LEVEL=8 CTEST_PARALLEL_LEVEL=1
stage configure configure
stage build cmake --build "$tree" --parallel 8

# CTest's JUnit describes executables, not individual GoogleTests. In particular
# an executable in which every surface case skipped can still exit zero.
check_reports() {
  python3 - "$1" "$run" "$tree" <<'PY'
import json
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET

phase, run, tree = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
expected = {"noassets": {"core_tests", "fixed_scheduler_tests", "renderer_regression_tests", "tcp_loopback_tests"},
            "assets": {"game_tests", "frontend_tests"}, "frontend": {"frontend_tests"},
            "renderer": {"renderer_regression_tests"}}[phase]
cases = ET.parse(run / f"{phase}.xml").findall(".//testcase")
seen = set()
for case in cases:
    name = case.attrib["name"]
    seen.add(name)
    if case.get("status") != "run" or any(case.find(tag) is not None for tag in ("skipped", "failure", "error")):
        sys.exit(f"{name}: did not pass CTest ({case.get('status')})")
    if phase == "noassets":
        continue  # display was intentionally not requested
    if phase == "renderer":
        report = run / "renderer-cases.json"
    else:
        # Take the new run's path from this invocation, never the 'latest' file
        # of a retained runtime. CTest is told to retain the start of output.
        output = case.findtext("system-out", "")
        match = re.search(r"^-- Asset test runtime and reports: (.+)$", output, re.MULTILINE)
        if not match:
            sys.exit(f"{name}: missing asset runtime identity in JUnit")
        directory = Path(match[1].strip())
        if directory.parent != tree / "test/runtime" / name or not re.fullmatch(r"[0-9a-f]{24}", directory.name):
            sys.exit(f"{name}: unexpected asset runtime: {directory}")
        report = directory / "results.json"
    print(f"{name}: {report}")
    with report.open() as f:
        suites = json.load(f)["testsuites"]
    passed = set()
    incomplete = []
    for suite in suites:
        for test in suite["testsuite"]:
            test_id = f"{suite['name']}.{test['name']}"
            if test["status"] == "NOTRUN" and (suite["name"].startswith("DISABLED_") or test["name"].startswith("DISABLED_")):
                continue
            if test["status"] != "RUN" or test["result"] != "COMPLETED" or test.get("failures"):
                incomplete.append(test_id)
            else:
                passed.add(test_id)
    if incomplete or not passed:
        sys.exit(f"{name}: no passing cases or incomplete cases: {', '.join(incomplete)}")
    if phase == "renderer" and "VulkanRendererRegression.NativeReadbackReturnsCoherentRgbaPixels" not in passed:
        sys.exit("renderer: missing completed native Vulkan pixel readback")
    if name == "frontend_tests" and not {
        "OptionalDevices.NoAudioDriverKeepsClientAndVoiceSettings",
        "OptionalDevices.MissingMicrophoneRetriesOnlyOnPreferenceChange",
    } <= passed:
        sys.exit("frontend: missing native SDL surface scenarios")
if expected - seen:
    sys.exit(f"{phase}: missing CTest executables: {sorted(expected - seen)}")
PY
}

test_phase() {
  local name=$1 label=$2 deadline=$3
  local -a launcher=()
  if [[ $mode != dev ]]; then
    launcher=(python3 scripts/ci/linux/with-test-display.py)
  fi
  if [[ $name == renderer ]]; then launcher+=(env "GTEST_OUTPUT=json:$run/renderer-cases.json"); fi
  stage "$name" "${launcher[@]}" ctest --test-dir "$tree" -j 1 -L "^${label}$" --no-tests=error \
    --timeout "$deadline" --output-on-failure --output-junit "$run/$name.xml" \
    --test-output-size-passed 65536 --test-output-size-failed 65536 --test-output-truncation tail
  stage "$name-evidence" check_reports "$name"
}

unset ASTERBOUND_RENDER_TEST_DISPLAY DISPLAY WAYLAND_DISPLAY GTEST_FILTER GTEST_OUTPUT GTEST_REPEAT \
  GTEST_SHARD_INDEX GTEST_TOTAL_SHARDS GTEST_ALSO_RUN_DISABLED_TESTS
case $mode in
  dev) test_phase noassets NoAssets 900 ;;
  assets) test_phase assets Assets 3600 ;;
  gui)
    test_phase renderer Renderer 900
    if [[ -n ${ASTERBOUND_ASSETS:-} ]]; then test_phase frontend Frontend 3600; fi
    ;;
esac
