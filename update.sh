#!/usr/bin/env bash
set -euo pipefail

repo=https://cdn77.cachyos.org/repo
mirror=https://mirror.cachyos.org/repo
archive=https://archive.cachyos.org/archive
epic=https://modules-cdn.eac-prod.on.epicgames.com/service/linux_x64/easyanticheat_eos_setup

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

die() { echo "$*" >&2; exit 1; }

# entry <name> <version> <hex sha256> <url1> <url2> ...
entry() {
    [[ -n $2 && $3 =~ ^[0-9a-f]{64}$ ]] || die "$1: unexpected version '$2' or sha256 '$3'"

    jq -n --arg name "$1" --arg version "$2" --arg sha256 "$3" \
        '{ ($name): { $version, $sha256, urls: $ARGS.positional } }' --args "${@:4}"
}

# cachyos <repo dir> <package> [name in sources.json]
cachyos() {
    local dir=$1 pkg=$2 name=${3:-$2}
    local reponame=${dir##*/}
    local db=$tmp/$reponame.db

    [[ -f $db ]] || curl -fsSL --retry 3 -o "$db" "$repo/$dir/$reponame.db"

    local desc filename version sha256
    # digit keeps linux-cachyos-eac from matching linux-cachyos-eac-headers
    desc=$(
        tar -xOf "$db" --wildcards "$pkg-[0-9]*/desc" |
        awk '/^%FILENAME%$/ { getline f }
             /^%VERSION%$/ { getline v }
             /^%SHA256SUM%$/ { getline s }
             END { if (f == "" || v == "" || s == "") exit 1; print f, v, s }'
    ) || die "$name: not found in the $reponame repo database"
    read -r filename version sha256 <<<"$desc"

    entry "$name" "$version" "$sha256" "$repo/$dir/$filename" "$mirror/$dir/$filename" "$archive/$reponame/$filename"
}

easyanticheat() {
    local bin=$tmp/easyanticheat_eos_setup
    curl -fsSL --retry 3 -o "$bin" "$epic"

    # version is the dotted string in .note.eac.version, a non-ELF error page gives none
    local version
    version=$(readelf -p .note.eac.version "$bin" | grep -aoE '[0-9]+(\.[0-9]+)+') || true

    [[ $version =~ ^[0-9]+(\.[0-9]+)*$ ]] || die "easyanticheat-eos: unexpected version '$version'"

    local sha256
    read -r sha256 _ < <(sha256sum "$bin")
    entry easyanticheat-eos "$version" "$sha256" "$epic"
}

# pipefail stops the script before mv if any entry fails
{
    easyanticheat
    cachyos x86_64/cachyos linux-cachyos-eac linux-cachyos-eac-bin
    cachyos x86_64/cachyos linux-cachyos-eac-headers linux-cachyos-eac-bin-headers
    cachyos x86_64_v3/cachyos-v3 linux-cachyos-eac linux-cachyos-eac-x86_64-v3-bin
    cachyos x86_64_v3/cachyos-v3 linux-cachyos-eac-headers linux-cachyos-eac-x86_64-v3-bin-headers
    cachyos x86_64_v4/cachyos-v4 linux-cachyos-eac linux-cachyos-eac-x86_64-v4-bin
    cachyos x86_64_v4/cachyos-v4 linux-cachyos-eac-headers linux-cachyos-eac-x86_64-v4-bin-headers
    cachyos x86_64_v4/cachyos-znver4 linux-cachyos-eac linux-cachyos-eac-znver4-bin
    cachyos x86_64_v4/cachyos-znver4 linux-cachyos-eac-headers linux-cachyos-eac-znver4-bin-headers
    cachyos x86_64/cachyos cachyos-eac-signing-key
    cachyos x86_64/cachyos systemd-boot-cachyos-signed systemd-boot-cachyos-eac-bin
} | jq -s -S add >"$tmp/sources.json"

# prints what changed, which the workflow uses as the commit message
jq -rn --argjson old "$(jq -c . sources.json 2>/dev/null || echo '{}')" --argjson new "$(<"$tmp/sources.json")" '
    $old + $new | keys[]
    | select($old[.] != $new[.])
    | "\(.): \($old[.].version // "new") -> \($new[.].version // "removed")"
'

mv "$tmp/sources.json" sources.json
