#!/usr/bin/env bash
# XINBA'S MOD, BUILT IN: the co-op, orders, recovery and pay runs by name, each once (tools/xinba_coop.sh; one or two copies at a time).
#   tools/xinba_coop_set.sh NAME [NAME ...]     (none: says the names, runs nothing)
cd "$(dirname "$0")/.."
O="--op-file=tools/xinba_coop_op.json --invuln"; L="--op-file=tools/xinba_coop_long.json --invuln"
[ $# = 0 ] && { echo "guns rail mix1 mix2 leave j20 tacsolo tacmp paywin paykia payrange"; exit 0; }
for n in "$@"; do case $n in
	guns) SECS=450 tools/xinba_coop.sh $n "$O --xc-tsf=su47e --xc-gun=j36l --xc-do=wait" "$O --xc-tsf=su47e --xc-gun=oth1200 --xc-rack=pod16 --xc-do=fire,rack";;
	rail) SECS=450 tools/xinba_coop.sh $n "$O --xc-tsf=su47e --xc-gun=j36l --xc-do=fire" "$O --xc-tsf=su47e --xc-gun=rail99 --xc-rack=aim54cpp --xc-do=fire,rack";;
	mix1) MOD_G=off SECS=300 tools/xinba_coop.sh $n "$O --xc-do=wait" "$O --xc-do=wait";;  # (the host has it on, the guest off: turned away at the door)
	mix2) MOD_H=off SECS=300 tools/xinba_coop.sh $n "$O --xc-do=wait" "$O --xc-do=wait";;
	leave) SECS=450 tools/xinba_coop.sh $n "$O --xc-tsf=su47e --xc-gun=oth1200 --xc-do=wait,fire" "$O --xc-tsf=su47e --xc-gun=oth1200 --xc-do=fire,leave";;
	j20) SECS=450 tools/xinba_coop.sh $n "$O --xc-tsf=su47e --xc-gun=amws120 --xc-ammo=HE --xc-do=fire" "$O --xc-tsf=j20 --xc-pintle=dualsword --xc-do=swords,sonic";;
	tacsolo) SECS=700 tools/xinba_coop.sh $n "$L --xc-tsf=su47e --xc-rack=pod16 --xc-do=rack,tac,wreck,box --kia=2@30";;
	tacmp) SECS=800 tools/xinba_coop.sh $n "$L --xc-tsf=f47 --xc-wing=su47e:type87v3:t87sword --xc-do=tac,wait --kia=2@20" "$L --xc-tsf=su47e --xc-gun=mk57 --xc-rack=mltms18 --xc-do=fire,rack,tac,wreck,box";;
	paywin) SECS=500 tools/xinba_coop.sh $n "--mission=line_cull --beat=kill_done --auto=story --invuln --xc-tsf=su47e";;  # (a mission of the game's own, not an operation: Research.debrief, then his settle())
	paykia) SECS=400 tools/xinba_coop.sh $n "--mission=line_cull --kia=me@12 --xc-tsf=su47e";;
	payrange) SECS=300 tools/xinba_coop.sh $n "--debug-scene=gun_range_beta --kia=me@12 --xc-tsf=su47e";;
	*) echo "no run called $n";;
esac; done
