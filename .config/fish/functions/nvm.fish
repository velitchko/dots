# SPDX-License-Identifier: GPL-3.0-or-later
# nvm for fish. Arch's nvm (pkglist-dev.txt) is a bash function, so run it in
# bash and take over the PATH it leaves behind: `nvm use 20` then works in the
# current fish session like it does in bash.
function nvm --description 'Node Version Manager (bash nvm, PATH synced to fish)'
    if not test -f /usr/share/nvm/init-nvm.sh
        echo "nvm: not installed (./install.sh --with-dev)" >&2
        return 127
    end
    # nvm's own output goes to stderr so stdout carries only the final PATH.
    set -l out (bash -c 'source /usr/share/nvm/init-nvm.sh; nvm "$@" >&2; s=$?; printf "%s\n" "$PATH"; exit $s' nvm $argv)
    set -l s $status
    test -n "$out[-1]"; and set -gx PATH (string split : -- $out[-1])
    return $s
end
