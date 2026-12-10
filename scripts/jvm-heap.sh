#!/bin/bash
# Source-only policy for the bundled macOS Apktool launcher.
# Values are in MiB. -Xmx is a ceiling, not a preallocation.
vkpatch_heap_mib() {
  local physical="$1" available="$2" ceiling budget
  case "$physical" in ''|*[!0-9]*) physical=8192;; esac
  case "$available" in ''|*[!0-9]*) available=0;; esac
  # The physical ceiling retains the previous normal-memory defaults and
  # allows large workstations to use more RAM when it is actually available.
  ceiling=3072
  if (( physical >= 131072 )); then ceiling=16384
  elif (( physical >= 65536 )); then ceiling=12288
  elif (( physical > 32768 )); then ceiling=8192
  elif (( physical > 16384 )); then ceiling=6144
  elif (( physical > 8192 )); then ceiling=4096
  fi
  if (( physical < 6144 )); then
    ceiling=$((physical / 2))
    if (( ceiling < 768 )); then ceiling=768; fi
  fi
  if (( available > 0 )); then
    # Keep one quarter of reclaimable memory outside the JVM and keep a
    # usable minimum for decoding. This is a conservative estimate, not a
    # hard guarantee against memory pressure or JVM out-of-memory errors.
    budget=$((available * 3 / 4))
    if (( budget < 1536 )); then budget=1536; fi
    if (( ceiling > budget )); then ceiling=$budget; fi
  fi
  printf '%s\n' "$ceiling"
}
vkpatch_vm_available_mib() {
  /usr/bin/awk '
    /page size of [0-9]+ bytes/ {
      line=$0; sub(/^.*page size of /,"",line); sub(/ bytes.*$/,"",line); page=line+0
    }
    /^Pages free:/ { free=$NF+0; havefree=1 }
    /^Pages inactive:/ { inactive=$NF+0; haveinactive=1 }
    END {
      if (page>0 && havefree && haveinactive) printf "%.0f\n", (free+inactive)*page/1048576
      else print 0
    }'
}
vkpatch_heap_self_test() {
  [[ "$(vkpatch_heap_mib 8192 6000)" == 3072 ]] &&
  [[ "$(vkpatch_heap_mib 16384 12000)" == 4096 ]] &&
  [[ "$(vkpatch_heap_mib 65536 40960)" == 12288 ]] &&
  [[ "$(vkpatch_heap_mib 131072 65536)" == 16384 ]] &&
  [[ "$(vkpatch_heap_mib 16384 2000)" == 1536 ]] &&
  [[ "$(vkpatch_heap_mib 16384 0)" == 4096 ]] &&
  [[ "$(vkpatch_heap_mib 4096 800)" == 1536 ]] &&
  [[ "$(vkpatch_heap_mib bad bad)" == 3072 ]] &&
  [[ "$(printf '%s\n' 'Mach Virtual Memory Statistics: (page size of 16384 bytes)' 'Pages free: 65536.' 'Pages inactive: 65536.' | vkpatch_vm_available_mib)" == 2048 ]] &&
  [[ "$(printf '%s\n' 'unexpected' | vkpatch_vm_available_mib)" == 0 ]]
}
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  [[ "${1:-}" == "--self-test" ]] || exit 2
  vkpatch_heap_self_test
fi
