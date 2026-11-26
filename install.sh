#!/bin/sh
set -eu
cd "$(dirname "$0")"
fail(){ echo "ERROR: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || fail 'Run as root on OpenWrt'
[ -f /etc/openwrt_release ] || fail 'OpenWrt required'
for c in uci jsonfilter wget awk grep sed mktemp; do command -v "$c" >/dev/null || fail "Missing $c"; done
[ -x /etc/init.d/firewall ] || fail 'OpenWrt firewall required'
for f in /usr/bin/arc-geo /usr/bin/arc-geo-core /etc/arc-geo-regions /etc/config/arcgeo /usr/bin/arc-geo-gui-remote; do [ ! -e "$f" ] || fail "Existing install ($f). Do not overwrite; see README."; done
[ -z "$(uci show firewall | grep -E '^firewall\.arc_' || true)" ] || fail 'Existing ARC firewall rules; do not mix versions'
printf 'Gaming PC IPv4 address (reserve it in DHCP): '; read -r PC
printf 'Gaming PC MAC address (AA:BB:CC:DD:EE:FF): '; read -r MAC
printf 'Source firewall zone [lan]: '; read -r SRC; SRC=${SRC:-lan}
printf 'Destination firewall zone [wan]: '; read -r DEST; DEST=${DEST:-wan}
printf '%s\n' "$PC" | awk -F. 'NF!=4{exit 1}{for(i=1;i<=4;i++)if($i !~ /^[0-9]+$/ || $i>255 || (length($i)>1 && substr($i,1,1)==0))exit 1}' || fail 'Invalid IPv4'
printf '%s\n' "$MAC" | grep -Eq '^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$' || fail 'Invalid MAC'
for z in "$SRC" "$DEST"; do case "$z" in ''|*[!a-zA-Z0-9_]*) fail 'Invalid zone';; esac; uci show firewall | grep -Eq "^firewall\.[^.]+\.name='$z'$" || fail "Unknown zone $z"; done
[ "$SRC" != "$DEST" ] || fail 'Zones must differ'
sh -n router/arc-geo; sh -n windows/arc-geo-gui-remote
umask 077
cat > /etc/config/arcgeo <<CFG
config settings 'main'
 option pc '$PC'
 option mac '$MAC'
 option src '$SRC'
 option dest '$DEST'
CFG
cp router/arc-geo /usr/bin/arc-geo; chmod 755 /usr/bin/arc-geo
cp router/arc-geo-regions /etc/arc-geo-regions; chmod 644 /etc/arc-geo-regions
cp windows/arc-geo-gui-remote /usr/bin/arc-geo-gui-remote; chmod 700 /usr/bin/arc-geo-gui-remote
printf '\nInstalled with no enabled filters. Run arc-geo regions europe or arc-geo status.\n'
