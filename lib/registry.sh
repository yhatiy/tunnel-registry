# shellcheck shell=bash
# Reader for the tunnel registry. The registry is a YAML document with a
# single top-level `tunnels:` list; every entry is a flat map of scalars.

registry_path() {
  printf '%s' "${TUNNEL_REGISTRY:-registry.yml}"
}

# Print every tunnel name in file order.
registry_names() {
  awk '
    /^[[:space:]]*-[[:space:]]*name:/ {
      name = $0
      sub(/^[[:space:]]*-[[:space:]]*name:[[:space:]]*/, "", name)
      sub(/[[:space:]]+$/, "", name)
      print name
    }
  ' "$(registry_path)"
}

# registry_field <name> <key> - print one scalar field, or nothing.
registry_field() {
  local wanted=$1 key=$2
  awk -v wanted="$wanted" -v key="$key" '
    /^[[:space:]]*-[[:space:]]*name:/ {
      name = $0
      sub(/^[[:space:]]*-[[:space:]]*name:[[:space:]]*/, "", name)
      sub(/[[:space:]]+$/, "", name)
      next
    }
    name == wanted {
      line = $0
      sub(/^[[:space:]]+/, "", line)
      field = line
      sub(/:.*/, "", field)
      if (field == key) {
        value = substr(line, length(field) + 2)
        sub(/^[[:space:]]+/, "", value)
        sub(/[[:space:]]+$/, "", value)
        print value
        exit
      }
    }
  ' "$(registry_path)"
}

registry_has() {
  local wanted=$1 name
  while IFS= read -r name; do
    [ "$name" = "$wanted" ] && return 0
  done < <(registry_names)
  return 1
}

is_port() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
  esac
  [ "$1" -ge 1 ] && [ "$1" -le 65535 ]
}

# registry_validate - report every problem and return non-zero if any.
registry_validate() {
  local file name host port local_port seen="" rc=0
  file=$(registry_path)
  if [ ! -f "$file" ]; then
    printf 'registry not found: %s\n' "$file" >&2
    return 1
  fi
  if [ -z "$(registry_names)" ]; then
    printf 'registry has no tunnels: %s\n' "$file" >&2
    return 1
  fi
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    case " $seen " in
      *" $name "*) printf '%s: duplicate entry\n' "$name" >&2; rc=1 ;;
    esac
    seen="$seen $name"
    host=$(registry_field "$name" host)
    port=$(registry_field "$name" port)
    local_port=$(registry_field "$name" local)
    [ -n "$host" ] || { printf '%s: missing host\n' "$name" >&2; rc=1; }
    is_port "$port" || { printf '%s: bad port %s\n' "$name" "${port:-<empty>}" >&2; rc=1; }
    is_port "$local_port" || { printf '%s: bad local port %s\n' "$name" "${local_port:-<empty>}" >&2; rc=1; }
  done < <(registry_names)
  [ "$rc" -eq 0 ] || printf 'registry %s has problems\n' "$file" >&2
  return "$rc"
}
