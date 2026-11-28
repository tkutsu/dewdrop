#!/bin/sh
# The clock's world map: the local zone, whether the clock is synced, then
# every zone in zone1970.tab as "coordinates zone offset", the offset as
# date's %z right now, then each zone named as an argument (a pinned city's
# zone the table leaves out) as "- zone offset". Run when the clock opens, at
# most hourly, so a daylight-saving change shows within the hour.
zoneinfo=/usr/share/zoneinfo
tab=$zoneinfo/zone1970.tab
printf 'local %s\n' "$(timedatectl show -p Timezone --value 2>/dev/null || readlink /etc/localtime | sed 's|.*/zoneinfo/||')"
printf 'synced %s\n' "$(timedatectl show -p NTPSynchronized --value 2>/dev/null)"
if [ -r "$tab" ]; then
    grep -v '^#' "$tab" | cut -f2,3 | while read -r coords zone; do
        printf '%s %s %s\n' "$coords" "$zone" "$(TZ=$zone date +%z)"
    done
fi
# date reads a zone it does not know as UTC, so only real ones are answered.
for zone in "$@"; do
    case "$zone" in *..*) continue ;; esac
    [ -f "$zoneinfo/$zone" ] && printf -- '- %s %s\n' "$zone" "$(TZ=$zone date +%z)"
done
