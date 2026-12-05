#!/usr/bin/env bash
# Invoke from the Asterbound checkout. No remote shell or host overrides.
set -euo pipefail
host=fleurs@198.44.178.249
ssh_opts=(-o BatchMode=yes -o IdentitiesOnly=yes -i "$HOME/.ssh/id_ed25519" -o StrictHostKeyChecking=yes -o IPQoS=16 -o ProxyCommand=none -o ProxyJump=none -o ConnectTimeout=15)
remote() { ssh "${ssh_opts[@]}" "$host" "$@"; }
case ${1-} in
  probe) [[ $# == 1 ]]; remote asterbound-vps probe ;;
  status) [[ $# == 2 && $2 =~ ^[[:alnum:]-]+$ ]]; remote asterbound-vps status "$2" ;;
  run)
    [[ $# == 2 && $2 =~ ^(dev|assets|gui)$ ]]
    [[ -z $(git status --porcelain=v1 --untracked-files=normal) ]] || { echo 'Commit the intended inputs first; worktree is dirty.' >&2; exit 1; }
    sha=$(git rev-parse --verify 'HEAD^{commit}')
    git cat-file -e "$sha:source/CMakeLists.txt"
    git cat-file -e "$sha:flake.lock"
    # The input repository is provisioned once, not recreated on each submission.
    printf -v git_ssh '%q ' ssh "${ssh_opts[@]}"
    GIT_SSH_COMMAND=$git_ssh git push --recurse-submodules=no "$host:/home/fleurs/work/asterbound/input" "$sha:refs/heads/inputs/$sha"
    remote asterbound-vps run "$2" "$sha" ;;
  *) echo 'usage: bash asterbound-submit.sh probe | run dev|assets|gui | status RUN-ID' >&2; exit 2 ;;
esac
