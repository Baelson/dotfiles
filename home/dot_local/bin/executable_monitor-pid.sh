#!/usr/bin/env bash
set -euo pipefail

# Samples one process's CPU, threads and memory alongside per-disk throughput
# from iostat, one row per interval.
#
# Usage: monitor-pid.sh [-d|--disk DISK]... [-n|--count N] <PID> [interval_sec]
#
#   -d, --disk DISK   a physical disk for iostat (disk0, disk4, ...). Repeat for
#                     more. Default: the physical disk under the process's working
#                     directory (an APFS volume resolves to its physical store).
#   -n, --count N     stop after N rows (default: run until interrupted)
#   -h, --help        show this help

usage() {
  sed -n '7,13p' "$0" | sed 's/^# \{0,1\}//'
}

# Prints the physical whole disk that holds path $1, as iostat names it.
physical_disk_for_path() {
  local dev node store
  dev=$(df -P "$1" | awk 'NR == 2 { print $1 }')
  node=${dev#/dev/}
  [[ "${node}" == disk* ]] || return 1
  # An APFS volume sits in a synthesized container that iostat cannot record.
  store=$(diskutil info "${node}" 2>/dev/null | awk -F': *' '/APFS Physical Store/ { print $2; exit }')
  if [[ -n "${store}" ]]; then
    node="${store}"
  fi
  diskutil info "${node}" 2>/dev/null | awk -F': *' '/Part of Whole/ { print $2; exit }'
}

DISKS=()
COUNT=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    -d|--disk)  DISKS+=("${2:?--disk needs a disk name}"); shift 2 ;;
    -n|--count) COUNT=${2:?--count needs a number}; shift 2 ;;
    -h|--help)  usage; exit 0 ;;
    --)         shift; break ;;
    -*)         echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    *)          break ;;
  esac
done

PID=${1:-}
INTERVAL=${2:-2}
if [[ -z "${PID}" ]]; then
  usage >&2
  exit 2
fi
if ! kill -0 "${PID}" 2>/dev/null; then
  echo "No process with PID ${PID}" >&2
  exit 1
fi

if [[ ${#DISKS[@]} -eq 0 ]]; then
  cwd=$(lsof -a -p "${PID}" -d cwd -Fn 2>/dev/null | awk '/^n/ { print substr($0, 2); exit }')
  disk=$(physical_disk_for_path "${cwd:-/}") || disk=""
  if [[ -z "${disk}" ]]; then
    echo "Could not find the disk under ${cwd:-/}; pass one with --disk" >&2
    exit 1
  fi
  DISKS=("${disk}")
fi

# ─── Column widths ───────────────────────────────
w_ts=19     # Timestamp
w_cpu=6     # %CPU
w_time=11   # CPU Time
w_thr=7     # Threads
w_mem=7     # MemMB
w_tps=12    # per-disk TPS
w_mbps=12   # per-disk MB/s
# ──────────────────────────────────────────────────

# ─── Build printf format strings ─────────────────
header_fmt="%-${w_ts}s %${w_cpu}s %${w_time}s %${w_thr}s %${w_mem}s"
data_fmt="%-${w_ts}s %${w_cpu}.2f %${w_time}s %${w_thr}d %${w_mem}.1f"
for _ in "${DISKS[@]}"; do
  header_fmt+=" %${w_tps}s %${w_mbps}s"
  data_fmt+=" %${w_tps}.0f %${w_mbps}.2f"
done
header_fmt+="\n"
data_fmt+="\n"
# ──────────────────────────────────────────────────

# ─── Print header row ────────────────────────────
headers=( Timestamp '%CPU' 'CPU Time' Threads MemMB )
for d in "${DISKS[@]}"; do
  headers+=( "${d}_TPS" "${d}_MBps" )
done
printf "${header_fmt}" "${headers[@]}"
# ──────────────────────────────────────────────────

# ─── Monitoring loop ─────────────────────────────
rows=0
while [[ ${COUNT} -eq 0 || ${rows} -lt ${COUNT} ]]; do
  TS=$(date '+%Y-%m-%d %H:%M:%S')

  # 1) %CPU, CPU Time, RSS(KB)
  read cpu cputime rss < <(ps -p "${PID}" -o %cpu= -o time= -o rss=)

  # 2) Thread count (integer)
  threads=$(ps -M -p "${PID}" 2>/dev/null | tail -n +2 | wc -l)

  # 3) Convert RSS → MB
  mem=$(awk "BEGIN{printf \"%.1f\", ${rss}/1024}")

  # 4) iostat → KB/t, TPS, MB/s per disk; skip KB/t, grab TPS & MB/s
  line=$(iostat -d "${DISKS[@]}" "${INTERVAL}" 2 | tail -n1)
  read -r -a io <<<"${line}"
  disk_vals=()
  for ((i=0; i<${#DISKS[@]}; i++)); do
    idx=$(( i*3 + 1 ))
    disk_vals+=( "${io[idx]}" "${io[idx+1]}" )
  done

  # 5) Print aligned data row
  printf "${data_fmt}" \
    "${TS}" "${cpu}" "${cputime}" "${threads}" "${mem}" \
    "${disk_vals[@]}"
  rows=$(( rows + 1 ))
done
# ──────────────────────────────────────────────────
