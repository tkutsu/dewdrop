#!/bin/sh
# The clock's world map: the local zone, whether the clock is synced, then
# every zone in zone1970.tab as "coordinates zone offset", the offset as
# date's %z right now. Run when the clock opens, at most hourly, so a
# daylight-saving change shows within the hour.
tab=/usr/share/zoneinfo/zone1970.tab
printf 'local %s\n' "$(timedatectl show -p Timezone --value 2>/dev/null || readlink /etc/localtime | sed 's|.*/zoneinfo/||')"
printf 'synced %s\n' "$(timedatectl show -p NTPSynchronized --value 2>/dev/null)"
[ -r "$tab" ] || exit 0
grep -v '^#' "$tab" | cut -f2,3 | while read -r coords zone; do
    printf '%s %s %s\n' "$coords" "$zone" "$(TZ=$zone date +%z)"
done
