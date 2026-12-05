#!/usr/bin/env bash
# Installed on the VPS as asterbound-vps. Only the fixed system service runs worker.
set -euo pipefail
umask 077
export LC_ALL=C
unit=asterbound-build.service
home=/home/fleurs
work=$home/work/asterbound
input=$work/input
native=$work/native
state=$home/.local/state/asterbound
runs=$state/runs
schema=asterbound-vps-v1

die() { printf 'asterbound-vps: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'EOF'
asterbound-vps probe
asterbound-vps run [dev|assets|gui] FULL-COMMIT
asterbound-vps status RUN-ID

As fleurs, supply a clean checkout at ~/work/asterbound/input with HEAD at the
requested commit. Alternatively, create a NEW bare repo at that path and push
committed inputs to refs/heads/inputs/<sha>; a bare repo cannot see sender edits.
Never use the managed native checkout as an input. Only submit trusted code.

probe/run print a run ID, not a build result. Check status after reconnecting;
~/.local/state/asterbound/current also holds the last published ID. Inspect
runs/<id>/worker.log for the service checks. A successful probe is required
on this boot and deployment; actual limits are rechecked on every run.
EOF
}
valid_id() { [[ $1 =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; }
valid_mode() { [[ $1 == dev || $1 == assets || $1 == gui ]]; }
valid_sha() { [[ $1 =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]]; }
owned_dir() { [[ ! -L $1 && -d $1 && -O $1 ]] || die "not an owned, real directory: $1"; }
owned_file() { [[ ! -L $1 && -f $1 && -O $1 ]] || die "not an owned, regular file: $1"; }
ensure_dir() {
  # Parents have already been checked, starting at the account home.
  if [[ ! -e $1 && ! -L $1 ]]; then mkdir -p -- "$1"; fi
  owned_dir "$1"
}
# Publish complete, private records with same-directory rename. Never source a record.
put() {
  local dest=$1 tmp
  shift
  tmp=$(mktemp -- "${dest%/*}/.write.XXXXXXXX")
  printf '%s\n' "$@" > "$tmp"
  mv -fT -- "$tmp" "$dest"
}
open_state() {
  local path
  for path in "$home/.local" "$home/.local/state" "$state"; do
    if [[ $cmd == probe || $cmd == run ]]; then ensure_dir "$path"; else owned_dir "$path"; fi
  done
  # Lock the stable directory inode itself. Never unlink or replace a lock file.
  exec 9<"$state"
}
check_format() {
  owned_file "$state/format"
  [[ $(<"$state/format") == "$schema" ]] || die "unknown state format in $state"
}
check_state() {
  check_format
  owned_dir "$runs"
}
init_state() {
  if [[ ! -e $state/format && ! -L $state/format ]]; then
    local entries
    shopt -s nullglob dotglob
    entries=("$state"/*)
    shopt -u nullglob dotglob
    (( ${#entries[@]} == 0 )) || die "refusing to adopt nonempty $state"
    put "$state/format" "$schema"
  fi
  check_format
  ensure_dir "$runs"
}
write_status() {
  put "$1/status" "state=$2" "stage=$3" "exit=$4" "updated=$(date --utc +%FT%TZ)"
}
read_current() {
  owned_file "$state/current"
  IFS= read -r current < "$state/current"
  valid_id "$current" || die 'invalid current run ID'
}
read_phase() {
  owned_file "$1/status"
  IFS= read -r phase < "$1/status"
  case $phase in state=queued|state=running|state=succeeded|state=failed|state=interrupted) ;; *) die 'invalid run status';; esac
}
unit_idle() {
  # A start job may be waiting on a dependency while the unit is still inactive.
  local jobs active
  jobs=$(systemctl --system list-jobs --no-legend --no-pager "$unit") || die 'cannot inspect service jobs'
  active=$(systemctl --system show --property=ActiveState --value "$unit") || die 'cannot inspect service state'
  [[ -z $jobs && ( $active == inactive || $active == failed ) ]]
}
# Called only holding the lock, after the manager confirms no service or job.
# Covers SIGKILL/OOM/reboot: a missing worker receipt is never a successful run.
settle_current() {
  if [[ ! -e $state/current && ! -L $state/current ]]; then return; fi
  read_current
  local old=$runs/$current
  owned_dir "$old"
  read_phase "$old"
  if [[ $phase == state=queued || $phase == state=running ]]; then
    write_status "$old" interrupted service-exited-without-receipt unknown
  fi
}
accepted_probe() {
  local id probe
  [[ -f $state/last-probe ]] || die 'submit a probe first'
  owned_file "$state/last-probe"
  IFS= read -r id < "$state/last-probe"
  valid_id "$id" || die 'invalid probe ID'
  probe=$runs/$id
  owned_dir "$probe"
  read_phase "$probe"
  [[ $phase == state=succeeded && $(<"$probe/request") == 'probe -' ]] || die 'a successful probe is required'
  [[ $(<"$probe/boot") == "$(</proc/sys/kernel/random/boot_id)" ]] || die 'new boot: probe again'
  if [[ $cmd == worker ]]; then
    [[ $(<"$probe/deployment") == "${BASH_SOURCE[0]} $ASTERBOUND_PIPELINE" ]] || die 'worker changed: probe again'
  fi
}
submit() {
  local mode=$1 sha=$2 id dir rc load
  # Keep dispatch independent of the SSH session as soon as a request is published.
  trap '' HUP PIPE
  flock -n 9 || die 'busy: another submitter or worker holds the workspace'
  init_state
  load=$(systemctl --system show --property=LoadState --value "$unit")
  [[ $load == loaded ]] || die "$unit is not loaded ($load)"
  unit_idle || die "$unit is busy; inspect the current run"
  settle_current
  if [[ $mode != probe ]]; then accepted_probe; fi
  IFS= read -r id < /proc/sys/kernel/random/uuid
  valid_id "$id" || die 'invalid generated run ID'
  dir=$runs/$id
  mkdir -- "$dir"
  put "$dir/request" "$mode $sha"
  write_status "$dir" queued submit -
  if [[ $mode == probe ]]; then put "$state/last-probe" "$id"; fi
  put "$state/current" "$id"
  printf '%s\n' "$id" || : # Broken SSH stdout must not cancel dispatch.
  if systemctl --system --no-ask-password --no-block start "$unit"; then
    return 0
  else
    rc=$?
    write_status "$dir" failed dispatch "$rc"
    return "$rc"
  fi
}
status() {
  local id=$1 dir=$runs/$1
  owned_dir "$dir"
  read_phase "$dir"
  if [[ $phase == state=queued || $phase == state=running ]]; then
    if flock -n 9 && unit_idle; then settle_current; fi
  fi
  owned_file "$dir/request"
  printf 'id=%s\nrequest=%s\ndir=%s\n' "$id" "$(<"$dir/request")" "$dir"
  cat -- "$dir/status"
}
check_cgroup() {
  [[ $(</proc/self/cgroup) == "0::/build.slice/$unit" ]] || die "worker must run inside the fixed system service ($unit)"
}
probe_limits() {
  local cg=/sys/fs/cgroup/build.slice high max quota period weight who w found=no daemon
  check_cgroup
  high=$(<"$cg/memory.high"); max=$(<"$cg/memory.max"); weight=$(<"$cg/cpu.weight")
  read -r quota period < "$cg/cpu.max"
  daemon=$(systemctl --system show --property=Slice --value nix-daemon.service)
  printf 'user=%s uid=%s cgroup=%s\nmemory.high=%s memory.max=%s cpu.max=%s %s cpu.weight=%s nix-daemon.slice=%s\nio.weight:\n' \
    "$(id -un)" "$EUID" "$(</proc/self/cgroup)" "$high" "$max" "$quota" "$period" "$weight" "$daemon"
  cat -- "$cg/io.weight"
  [[ $daemon == build.slice ]] || die 'nix-daemon is not in build.slice'
  [[ $high =~ ^[0-9]+$ && $max =~ ^[0-9]+$ && $quota =~ ^[0-9]+$ && $period =~ ^[0-9]+$ && $weight =~ ^[0-9]+$ ]] || die 'missing or unlimited slice budget'
  (( 0 < high && high <= 20*1024**3 && 0 < max && max <= 24*1024**3 && 0 < period && 0 < quota && quota <= 32*period && 0 < weight && weight <= 25 )) || die 'slice budget outside the approved ceiling'
  while read -r who w; do
    [[ $w =~ ^[0-9]+$ ]] && (( 0 < w && w <= 25 )) || die 'I/O weight outside the approved ceiling'
    if [[ $who == default ]]; then found=yes; fi
  done < "$cg/io.weight"
  [[ $found == yes ]] || die 'no default I/O weight'
}
repo_git() { git -c core.hooksPath=/dev/null -c core.fsmonitor=false -c protocol.allow=never -c protocol.file.allow=always "$@"; }
src_git() { repo_git -C "$input" "$@"; }
dst_git() { repo_git -C "$native" "$@"; }
require_clean() {
  local changes
  changes=$(repo_git -C "$1" status --porcelain=v1 --untracked-files=normal --ignore-submodules=none)
  [[ -z $changes ]] || die "refusing dirty tree: $1"
}
check_input() {
  local bare root
  bare=$(src_git rev-parse --is-bare-repository)
  if [[ $bare == true ]]; then
    root=$(src_git rev-parse --absolute-git-dir)
  else
    root=$(src_git rev-parse --show-toplevel)
    [[ $(src_git rev-parse --verify HEAD) == "$sha" ]] || die 'input HEAD differs from the requested commit'
    require_clean "$input"
  fi
  [[ $root == "$input" ]] || die 'input is not the root of its own repository'
  [[ $(src_git cat-file -t "$sha") == commit ]] || die 'input is not a commit object'
}
sync_checkout() {
  local fmt tmp identity head path
  owned_dir "$home/work"; owned_dir "$work"; owned_dir "$input"
  # No refresh writes to the input index, aliases from login Git config, or replace refs.
  local -x GIT_OPTIONAL_LOCKS=0 GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_NO_REPLACE_OBJECTS=1 GIT_TERMINAL_PROMPT=0
  check_input
  if [[ ! -e $native && ! -L $native ]]; then
    fmt=$(src_git rev-parse --show-object-format)
    tmp=$(mktemp -d -- "$work/.native.XXXXXXXX")
    repo_git init --quiet --template= --object-format="$fmt" "$tmp"
    put "$state/native-identity" "$(stat -c '%d:%i' -- "$tmp")"
    mv -nT -- "$tmp" "$native"
  fi
  owned_dir "$native"; owned_file "$state/native-identity"
  identity=$(stat -c '%d:%i' -- "$native")
  [[ $identity == "$(<"$state/native-identity")" ]] || die "refusing to adopt a different checkout at $native"
  owned_dir "$native/.git"
  [[ $(dst_git rev-parse --show-toplevel) == "$native" ]] || die 'unexpected checkout root'
  require_clean "$native"
  if ! dst_git cat-file -e "$sha^{commit}" 2>/dev/null; then
    dst_git fetch --no-tags --no-auto-maintenance --no-write-fetch-head --recurse-submodules=no "$input" "$sha"
  fi
  if head=$(dst_git rev-parse --verify --quiet HEAD) && [[ $head == "$sha" ]]; then :; else
    dst_git checkout --quiet --detach --no-overwrite-ignore "$sha"
  fi
  [[ $(dst_git rev-parse HEAD) == "$sha" ]] || die 'checkout does not match the request'
  for path in "$native/build" "$native/build/native" "$native/dist"; do
    if [[ -e $path || -L $path ]]; then owned_dir "$path"; fi
  done
  cd -- "$native"
  dst_git ls-files --error-unmatch -- flake.lock >/dev/null
  owned_file flake.lock
  sha256sum -- flake.lock > "$dir/flake.lock.sha256"
}
finish_worker() {
  local rc=$?
  trap - EXIT
  if (( rc == 0 )); then write_status "$dir" succeeded "$stage" 0; else write_status "$dir" failed "$stage" "$rc"; fi
  exit "$rc"
}
worker() {
  # Refuse calls from the login shell before touching a queued request.
  check_cgroup
  flock -x 9
  check_state
  read_current
  dir=$runs/$current
  owned_dir "$dir"; read_phase "$dir"
  [[ $phase == state=queued ]] || die 'no queued request'
  stage=validate
  trap finish_worker EXIT
  trap 'exit 143' TERM
  exec >> "$dir/worker.log" 2>&1
  owned_file "$dir/request"
  read -r mode sha extra < "$dir/request"
  [[ -z $extra ]] || die 'malformed request'
  [[ ${ASTERBOUND_PIPELINE:-} == /nix/store/* && -f $ASTERBOUND_PIPELINE ]] || die 'missing installed pipeline'
  put "$dir/boot" "$(</proc/sys/kernel/random/boot_id)"
  put "$dir/deployment" "${BASH_SOURCE[0]} $ASTERBOUND_PIPELINE"
  put "$dir/invocation" "${INVOCATION_ID:?missing systemd invocation ID}"
  stage=probe
  write_status "$dir" running "$stage" -
  probe_limits
  if [[ $mode == probe && $sha == - ]]; then return; fi
  valid_mode "$mode" && valid_sha "$sha" || die 'invalid build request'
  accepted_probe
  stage=sync
  write_status "$dir" running "$stage" -
  sync_checkout
  stage=pipeline
  write_status "$dir" running "$stage" -
  # Do not pass the writer lease to arbitrary descendants. The service manager
  # owns their cgroup, and the submitting side also requires a quiescent unit.
  bash "$ASTERBOUND_PIPELINE" "$mode" "$dir" 9<&-
}

cmd=${1:-help}
case $cmd in
  probe|worker) (( $# == 1 )) || die 'unexpected arguments' ;;
  run)
    case $# in 2) mode=dev; sha=$2 ;; 3) mode=$2; sha=$3 ;; *) usage >&2; exit 2 ;; esac
    valid_mode "$mode" && valid_sha "$sha" || die 'expected dev|assets|gui and a full lowercase commit ID'
    ;;
  status) (( $# == 2 )) && valid_id "$2" || die 'expected a run UUID' ;;
  help|--help|-h) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac
[[ $(id -un) == fleurs && $UID == "$EUID" && $HOME == "$home" ]] || die 'only the fleurs account on the VPS can use this controller'
owned_dir "$home"
open_state
case $cmd in
  probe) submit probe - ;;
  run) submit "$mode" "$sha" ;;
  status) check_state; status "$2" ;;
  worker) worker ;;
esac
