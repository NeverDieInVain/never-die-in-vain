# CP generic lines

RECORDED 2026-12-19: all 43, in data/radio_lines_operations.json (Japanese, tags and takes there). The Developer approved the script and rewrote cp_op_armour_arrived. cp_op_withdraw is addressed to all units, so its "All units," comes from the radio's addressee.

Reusable CP radio lines for missions made in GAME OPERATIONS. An event plays one with `["say", "cp_op_<id>"]`, or `["urgent", ...]` for the urgent ones.

Each line is the body of a call. The radio adds the addressee and "this is CP" in front ("Taka Flight, this is CP, ..."), so the lines carry no names or callsigns. Whatever the map needs to say (which objective, which hill) goes in the HUD's objective text.

CP speaks Japanese with English subtitles, like every other CP line. The English below is the subtitle. The Japanese is translated at recording.

Draft: my version after a GPT human-speech pass. GPT's clearer military wording is kept, but its clipped fragments ("Two more minutes. Keep the line together.") are put back into whole sentences. 43 lines, 43 clips.

## Orders
| id | to | line |
| --- | --- | --- |
| cp_op_move_waypoint | flight | Proceed to the marked waypoint and hold there until you get further orders. |
| cp_op_move_objective | flight | Your objective is marked on the map. Move up to it and report any contact on the way. |
| cp_op_hold_position | flight | Hold your position. Nothing gets through, and nobody pulls back until I give the order. |
| cp_op_hold_line | flight | Move up to the line and hold it, because the ground units can't stop this on their own. |
| cp_op_engage_herd | flight | A herd is holding at the marked position. Move in and clear it out. |
| cp_op_sweep | flight | Sweep the area around the objective and take out any contacts that are still left. |
| cp_op_escort_armour | flight | Our armour is moving up. Stay with them and keep the BETA off their flanks. |
| cp_op_fall_back | flight | Fall back to the next marked position, and keep firing as you withdraw. |
| cp_op_new_orders | flight | There's been a change of plan. Your new orders are on the map, so get moving. |

## Intel
| id | to | line |
| --- | --- | --- |
| cp_op_no_lasers | flight | Satellite imaging shows no Laser-class anywhere in the area. You're clear to gain altitude, but stay alert. |
| cp_op_lasers_present | flight | Laser-class are active in the area. Stay low and keep out of their line of sight. |
| cp_op_no_forts | flight | Reconnaissance hasn't found any Fort-class with this group, so the heaviest you'll see is Destroyer-class. |
| cp_op_forts_present | flight | Fort-class are confirmed in the area. Keep your distance and leave them to the artillery. |
| cp_op_big_herd | flight | A large herd is heading your way, and it's bigger than anything we've seen today. |
| cp_op_wave_north | flight | The seismic sensors are picking up another wave coming in from the north. |
| cp_op_wave_south | flight | The seismic sensors are picking up another wave coming in from the south. |
| cp_op_wave_east | flight | The seismic sensors are picking up another wave coming in from the east. |
| cp_op_wave_west | flight | The seismic sensors are picking up another wave coming in from the west. |
| cp_op_wave_sea | flight | Another wave is coming ashore from the sea. |
| cp_op_second_group | flight | A second group is moving up behind the first, so be ready for it. |
| cp_op_quiet | flight | The sensors have gone quiet for now. Reload while you've got the chance. |
| cp_op_more_coming | flight | There are more coming up behind this group. Keep the pressure on. |

## Support
| id | to | line |
| --- | --- | --- |
| cp_op_armour_coming | flight | Reinforcements are on the way. An armoured company is moving up to support you. |
| cp_op_armour_arrived | flight | The armoured division is almost at your position. They'll give you fire support once they're in range. |
| cp_op_supply_inbound | flight | A supply container is inbound to your position. Reload as soon as it lands. |
| cp_op_artillery | flight | Artillery is firing on the marked area. Stay clear until the barrage lifts. |
| cp_op_bombers | flight | Bombers are inbound. Stay clear of the target area until they've finished their run. |

## Holding
| id | to | line |
| --- | --- | --- |
| cp_op_hold_long | flight | Hold for as long as you can. There's no relief on the way yet. |
| cp_op_hold_five | flight | You need to hold out for five more minutes. |
| cp_op_hold_two | flight | Two more minutes and it's over. Keep the line together. |
| cp_op_hold_one | flight | Just one more minute. Hold on. |
| cp_op_holding_well | flight | You're doing well, and the line is still holding. |
| cp_op_halfway | flight | You're halfway through. Keep it going. |

## Warnings (urgent)
| id | to | line |
| --- | --- | --- |
| cp_op_ally_attacked | flight | Our ground units are under attack. Get over there and support them. |
| cp_op_ally_lost | flight | We've lost one of the armoured units. Protect the ones that are left. |
| cp_op_line_breaking | flight | The line's about to break. Get to the gap, now! |
| cp_op_flank | flight | They're moving around your flank. Watch your side. |
| cp_op_civilians | flight | There are still civilians in the area, so watch your fire. |

## Endings
| id | to | line |
| --- | --- | --- |
| cp_op_success | flight | The objective is complete. Good work. Form up and return to base. |
| cp_op_success_held | flight | You held the line, and the area is secure. Return to base. |
| cp_op_withdraw | all | We can't hold this position any longer. All units, withdraw now. |
| cp_op_objective_lost | flight | The objective is lost. Pull back to base while the route is still open. |
| cp_op_rtb | flight | Return to base, and stay low on the way back. |
