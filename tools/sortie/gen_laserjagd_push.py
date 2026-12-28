import json, sys
OUT = sys.argv[1]
MIX = {"tank": 0.6, "warrior": 0.24, "grappler": 0.09, "destroyer": 0.07}
ROUTES = {
    "valley": ("{route_valley}", "{route_valley_ja}", "Straight up the valley floor along the road: the shortest way, and where the herds walk."),
    "east": ("{route_east}", "{route_east_ja}", "Round the east through the Ishida valley and back over the Kita-sawa: longer, the ridges between you and the Laser-class most of the way."),
    "west": ("{route_west}", "{route_west_ja}", "Hugging the western valley wall: the slope's shadow masks you from Laser-class out in the open, but the herds come down it."),
}
WAVE_LINES = [["st_sj_02_contact", "st_sj_01_through"], ["st_sj_03_more", "st_sj_01_keepgoing"], ["st_sj_02_again", "st_sj_03_howmany"]]
VARIANTS = [("valley1", "valley", 1, 2, {"hard": 3, "harder": 2, "brutal": 1}),
            ("valley2", "valley", 2, 3, {"hard": 2, "harder": 3, "brutal": 2}),
            ("east2", "east", 2, 3, {"hard": 2, "harder": 2, "brutal": 2}),
            ("west2", "west", 2, 3, {"hard": 2, "harder": 2, "brutal": 2}),
            ("valley3", "valley", 3, 5, {"hard": 0, "harder": 1, "brutal": 3})]
for vid, route, n, threat, w in VARIANTS:
    name, ja, about = ROUTES[route]
    pack = {"stage": "push", "id": vid, "name": "%s, %d WAVE%s" % (name, n, "S" if n > 1 else ""),
            "about": about + " %d advance wave%s on the way." % (n, "s" if n > 1 else ""),
            "threat": threat, "weight": w,
            "entry": {"mode": "noe"}, "exit": {"mode": "noe", "at": "role:push.%s.2" % route},
            "facts": [{"en": "ROUTE: %s" % name, "ja": "経路：%s" % ja, "when": "brief"},
                      {"en": "%d ADVANCE WAVE%s" % (n, "S" if n > 1 else ""), "ja": "前衛群 %d" % n, "when": "brief"}],
            "formations": [], "beats": []}
    waves = []
    for i in range(n):
        wi = i if n == 3 else (i * 2 if n == 2 else 1)  # 1 wave: the middle spot; 2: first and last
        g = "push_w%d" % (i + 1)
        waves.append((g, wi))
        pack["formations"].append({"group": g, "at": "role:push_waves.%s.%d" % (route, wi), "rx": 330.0, "rz": 150.0,
                                   "count": 300 if i < 2 else 340, "asleep": True, "drift": 0.0, "mix": MIX})
    pack["briefing"] = [{"line": "sj_b_push%d" % n, "title": "PUSH - %s" % name, "chip": 2,
                         "cam": {"fit": ["role:front.cross", "role:push.%s.2" % route, "role:nest.sector"], "pad": 800},
                         "params": ["BETA"],
                         "do": [{"t": "route", "id": "push", "pts": ["role:front.cross", "role:push.%s.0" % route, "role:push.%s.1" % route, "role:push.%s.2" % route],
                                 "flight": 4, "label": "NOE < 40 m", "label_at": 1, "secs": 2.5, "keep": True}]
                         + [{"t": "beta", "id": "w%d" % k, "at": "role:push_waves.%s.%d" % (route, wi), "rx": 330, "rz": 150, "label": "WAVE %d" % (k + 1), "delay": 1.0 + k * 0.6, "secs": 1.0} for k, (g, wi) in enumerate(waves)]}]
    pack["params"] = [["BETA", "%d advance wave%s (~300 each) between the line and the Laser-class; ~1,200 BETA screen the Laser-class groups" % (n, "s" if n > 1 else "")]]
    pts = ["role:push.%s.%d" % (route, k) for k in range(3)]
    # One beat per leg; a wave wakes as its leg starts and rolls on the flight.
    leg_of = {wi: g for g, wi in waves}
    for k in range(3):
        bid = "push_%s_%d" % (vid, k)
        cues = []
        if k in leg_of:
            g = leg_of[k]
            wn = [x for x, (gg, _) in enumerate(waves) if gg == g][0]
            cues += [[0.0, "wake", g], [0.0, "advance", g, "flight", 16.0], [3.0, "urgent", WAVE_LINES[wn][0]], ["+0.3", "say", WAVE_LINES[wn][1]]]
        if k == 0:
            cues.insert(0, [0.5, "say", "st_sj_cp_push"])
        beat = {"id": bid, "objective": "PUSH - PUNCH THROUGH", "key": "FOLLOW TAKA-1 - OVER THEM AT 30 M, MINIMUM ENGAGEMENT", "waypoint": "lead", "pilot": "follow",
                "start": "role:front.cross" if k == 0 else pts[k - 1], "start_heading": pts[k],
                "lead": {"mode": "route", "to": pts[k], "speed": 90.0, "agl": 32.0},
                "cues": cues, "until": {"arrive": 350.0}, "next": "push_%s_%d" % (vid, k + 1) if k < 2 else "@next"}
        if k in leg_of:
            beat["awake"] = [leg_of[k]]
        pack["beats"].append(beat)
    json.dump(pack, open("%s/push_%s.json" % (OUT, vid), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("ok")
