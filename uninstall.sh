#!/bin/sh
set -eu
[ "$(id -u)" = 0 ] || exit 1
[ -f /etc/config/arcgeo ] || { echo 'V4 install not found; refusing'; exit 1; }
printf 'Revoke all Windows GUI keys via each control panel first. Continue removing V4 rules and files? [y/N] '; read -r ans
[ "$ans" = y ] || exit 1
[ -z "$(uci changes firewall)" ] || { echo 'Uncommitted firewall changes'; exit 1; }
mkdir /tmp/arc-geo.lock || { echo 'ARC change in progress'; exit 1; }
b=$(mktemp /tmp/arc-uninstall.XXXXXX); trap 'rm -f "$b"; rmdir /tmp/arc-geo.lock' EXIT
cp /etc/config/firewall "$b"
rollback(){ uci -q revert firewall || true; cp "$b" /etc/config/firewall; /etc/init.d/firewall reload || true; exit 1; }
for s in $(uci show firewall | sed -n 's/^firewall\.\(arc_geo_[a-z0-9_]*\)=rule$/\1/p'); do uci delete "firewall.$s" || rollback; done
uci commit firewall || rollback
/etc/init.d/firewall reload || rollback
# Remove only keys marked with this exact forced command (including public GUI installs).
f=/etc/dropbear/authorized_keys
if [ -f "$f" ]; then t=$(mktemp /etc/dropbear/arc-uninstall.XXXXXX); awk 'index($0,"command=\"/usr/bin/arc-geo-gui-remote\"")==0' "$f" > "$t"; chmod 600 "$t"; mv "$t" "$f"; fi
rm -f /usr/bin/arc-geo /usr/bin/arc-geo-gui-remote /etc/arc-geo-regions /etc/config/arcgeo
echo 'ARC Geo-Filter removed.'
