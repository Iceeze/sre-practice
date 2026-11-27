#!/usr/bin/env bash
set -eu

url=${1:-http://127.0.0.1:8888/version}
total=200
v1=0
v2=0
other=0
errors=0

curl_cmd=curl
curl_options=(--silent --show-error --fail --max-time 5)
case $url in
    http://127.0.0.1:*|http://localhost:*)
        curl_options+=(--noproxy '*')
        if [[ -n ${WSL_DISTRO_NAME:-} ]] || grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; then
            curl_cmd=curl.exe
        fi
        ;;
esac

version_json='^[[:space:]]*\{[[:space:]]*"version"[[:space:]]*:[[:space:]]*"([^"]*)"[[:space:]]*\}[[:space:]]*$'

printf 'Отправляю %d запросов на %s\n' "$total" "$url" >&2
for ((i = 0; i < total; i++)); do
    if ! body=$("$curl_cmd" "${curl_options[@]}" "$url" 2>&1); then
        if ((errors == 0)); then
            printf 'Запрос %d к %s завершился ошибкой: %s\n' "$((i + 1))" "$url" "$body" >&2
        fi
        errors=$((errors + 1))
    elif [[ $body =~ $version_json ]]; then
        case ${BASH_REMATCH[1]} in
            v1.2.0) v1=$((v1 + 1)) ;;
            v2.0.0) v2=$((v2 + 1)) ;;
            *) other=$((other + 1)) ;;
        esac
    else
        other=$((other + 1))
    fi
done

print_row() {
    local count=$2
    local tenths=$((count * 1000 / total))
    printf '%-15s %5d %5d.%d%%\n' "$1" "$count" "$((tenths / 10))" "$((tenths % 10))"
}

printf '%-15s %5s %8s\n' 'Result' 'Count' 'Share'
print_row 'v1.2.0' "$v1"
print_row 'v2.0.0' "$v2"
print_row 'Other responses' "$other"
print_row 'Request errors' "$errors"
print_row 'Total' "$total"
