extends RefCounted
## Practice uses the real editor and its undo stack. Only the editor carries
## progress across a test flight. No lesson state is written into a mission.
const Lessons = preload("res://scripts/custom_missions/presets.gd")
const MANUAL = "res://data/mission_builder_manual.txt"
const NAMES = ["First Contact","Hold the Line","Operation Evacuation"]
const DESCRIPTIONS = [
	"Start from an empty map. Place a pair of TSFs, direct a herd and fly the battle.",
	"Give a defence depth. Set a formation, bring up reserves and hold for 30 minutes.",
	"Script a convoy extraction. Chain a CP call to a victory condition and test the balance."
]
const STEPS = [
	[
		["Flight","Choose F-4 Phantom on the left. Click near the bottom of the map to place two TSFs. Leave Allow player takeover on."],
		["Opposition","Choose Mixed BETA herd and click north of the flight. Drag the symbol to reposition it. Keep the groups apart."],
		["Advance","Select the herd. Choose Draw advance on the right, click near your flight and right-click to finish the order."],
		["Test flight","Press F5. In spectator mode use Tab and hold T to take a seat. Backspace hands it back. Press Esc then Enter to return to the editor."]
	],
	[
		["Formation","Select steel in the group list. Change Formation from Line to Wedge. Zoom in with Formation above the map to check the spacing."],
		["Patrol","Select raven. Choose Draw route and click two points around steel. Right-click to finish. Drag a numbered point to adjust it."],
		["Reinforcements","Select relief. In the inspector set Arrival (s) to 45. This flight joins the battle 45 seconds after it starts."],
		["Defence","Select steel and choose Protect this group. Scroll down and use 30 min to keep at least one tank alive for 1800 seconds."],
		["Endless waves","Select assault and open Group setup. Enable Endless BETA waves. Leave the interval at 60 seconds and close the panel. Only casualties return. Try Progressive waves later to raise the limit."]
	],
	[
		["Convoy","Steel has two waypoints. Select steel and add Wait. Set the final wait to 24 seconds to represent loading at the far end."],
		["Radio","In Events add an event. When Last waypoint reached by steel, choose New objective, enter the evacuation order and select the evacuate CP line. Apply event."],
		["Extraction","Add a second event. Set After to your new objective, When to Seconds elapsed, delay to 1, Then to Win mission. Apply event. The loading wait is already part of the route."],
		["Trial","Close Events. In Review choose Run AI trial. The accelerated battle returns here with a casualty report. A failed evacuation also teaches you about balance."],
		["Balance","In Review, use Apply balance suggestion or change BETA strength by 20%. Close Review. Save your draft or rerun the test to compare outcomes."]
	]
]
var ed
var panel
var counter
var prompt
var demo
var next
var progress = {}
var chapter = -1
var sections = []


func setup(host):
	ed = host
	panel = ed._panel(ed.board,0,14,7,ed.TILE)
	var row = ed._row(panel,12)
	counter = ed._label(row,"",13,ed.CYAN,true)
	counter.custom_minimum_size.x = 158
	prompt = ed._label(row,"",14,ed.PALE,false,true)
	prompt.custom_minimum_size.x = 440
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.clip_text = false
	prompt.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	demo = ed._btn(row,"Show me",demonstrate,ed.GOLD,false,"Perform this step on your draft. You can undo the edit.")
	next = ed._btn(row,"Next",advance,ed.CYAN)
	ed._btn(row,"End lesson",end,ed.DIM,false,"Stop guidance and keep editing this mission.")
	panel.hide()


func resume(restore):
	progress = restore.get("academy",{})
	if progress:
		progress.played = true
		if restore.get("result",{}):
			progress.trial = true
		refresh()


func help_page(t):
	t.head.text = "MISSION BUILDER ACADEMY"
	if sections.is_empty():
		var text = FileAccess.get_file_as_string(MANUAL).replace("\r","")
		sections = Array(text.split("\n## ")).slice(1)
	if chapter>=0 and chapter<sections.size():
		var nav = ed._row(t.pane,10)
		ed._btn(nav,"‹   Academy",_chapter.bind(-1),ed.CYAN)
		var titles = {}
		for i in sections.size():
			titles[str(i)] = sections[i].get_slice("\n",0)
		t.option(nav,"Player manual",titles,str(chapter),func(k): _chapter(int(k)),390)
		ed._btn(nav,"Previous",_chapter.bind(chapter-1)).disabled = chapter==0
		ed._btn(nav,"Next",_chapter.bind(chapter+1)).disabled = chapter+1>=sections.size()
		ed._rule(t.pane)
		t.line(sections[chapter].trim_prefix(titles[str(chapter)]).strip_edges(),ed.PALE)
		t.message("Chapter %d of %d    /    Scroll to read. Press F1 or Esc to return." % [chapter+1,sections.size()])
		return
	var top = ed._row(t.pane,12)
	ed._label(top,"Learn on the map",18,ed.CYAN,true,true)
	ed._btn(top,"Player manual",_chapter.bind(0),ed.GOLD)
	if progress:
		ed._btn(top,"Resume lesson",_resume_lesson,ed.CYAN)
	t.line("Try each step yourself or use Show me to apply it. Next checks the actual mission. End lesson leaves the draft open.",ed.DIM)
	for i in NAMES.size():
		ed._rule(t.pane)
		var row = ed._row(t.pane,12)
		var label = "%02d    %s" % [i+1,NAMES[i]]
		if i in Game.get_meta("academy_completed",[]):
			label += "    ✓"
		ed._label(row,label,17,ed.PALE,true,true)
		ed._btn(row,"Restart" if progress.get("lesson",-1)==i else "Start lesson",start.bind(i),ed.CYAN)
		t.line(DESCRIPTIONS[i],ed.DIM)
	t.message("Each lesson starts a new draft on Kitayama. Save your current mission first. F1 opens Help.")


func _chapter(i):
	chapter = i
	ed.workshop.scroll.scroll_vertical = 0
	ed.workshop.render()


func _resume_lesson():
	ed.workshop.help_from = ""
	ed.workshop.close()


func start(i):
	_resume_lesson()
	ed._guard(_begin.bind(i))


func _begin(i):
	var p = Vector2(-300,1950)
	var draft = ed.Document.new()
	var plan = Lessons.make("kitayama",0,p)
	plan.title = NAMES[i]
	plan.briefing = DESCRIPTIONS[i]
	if i==1:
		plan.groups["steel"] = Lessons.ally("mbt",8,p)
		plan.groups["raven"] = Lessons.ally("f15",4,p+Vector2(-270,400))
		plan.groups["relief"] = Lessons.ally("f4",2,p+Vector2(400,800),"line",[{"do":"move","to":Lessons.point(p)}])
		plan.groups["assault"] = Lessons.herd(60,p+Vector2(0,-1300),p)
		plan.start.takeover = ["raven","relief"]
	elif i==2:
		plan = Lessons.make("kitayama",5,p)
		plan.title = NAMES[i]
		plan.briefing = "Escort Steel to the north checkpoint and hold while the crews load. At least one tank must survive."
		# Keep the convoy's loss rule. The learner builds the stage and win rule.
		plan.events.pop_back()
		plan.events[0].text = "Escort Steel to the northern loading point."
	draft.reset(plan)
	draft.saved = ""
	ed._replace(draft)
	progress = {"lesson":i,"step":0,"played":false,"trial":false,"balanced":false}
	ed.workshop.report = ""
	refresh()
	ed._resize.call_deferred()
	ed.plot.fit.call_deferred()


func end():
	progress = {}
	panel.hide()


func instruction():
	return STEPS[progress.lesson][progress.step][1]


func _group(unit):
	for id in ed.doc.plan.groups:
		if ed.doc.plan.groups[id].unit==unit:
			return id
	return ""


func _stage():
	for e in ed.doc.plan.get("events",[]):
		if e.when=="route" and e.get("source")=="steel" and e.action=="stage" and e.get("cue")=="evacuate":
			return e.id
	return ""


func done_step():
	var p = ed.doc.plan
	var g = p.groups
	var i = progress.step
	match progress.lesson:
		0:
			var flight = _group("f4")
			var herd = _group("beta_mixed")
			match i:
				0: return flight!="" and g[flight].count==2 and flight in p.start.takeover
				1: return herd!="" and flight!="" and ed.doc.point(g[herd].at).distance_to(ed.doc.point(g[flight].at))>=100
				2: return herd!="" and g[herd].orders.any(func(o): return o.do=="advance") and ed.plot.tool==""
				3: return progress.played
		1:
			match i:
				0: return g.has("steel") and g.steel.formation=="wedge"
				1: return g.has("raven") and g.raven.orders.filter(func(o): return o.do=="move").size()>=2 and ed.plot.tool==""
				2: return g.has("relief") and g.relief.get("arrival_s")==45
				3: return p.objectives.any(func(o): return o.group=="steel" and o.seconds==1800)
				4: return g.has("assault") and g.assault.get("repeat_s")==60
		2:
			match i:
				0: return g.has("steel") and not g.steel.orders.is_empty() and g.steel.orders.back().get("seconds")==24
				1: return _stage()!=""
				2: return _stage()!="" and p.events.any(func(e): return e.action=="win" and e.get("after")==_stage() and e.when=="time" and e.get("value")==1)
				3: return progress.trial
				4: return progress.balanced
	return false


func refresh():
	panel.visible = not progress.is_empty()
	if not progress:
		return
	var steps = STEPS[progress.lesson]
	var done = done_step()
	counter.text = "ACADEMY    %d / %d\n%s" % [progress.step+1,steps.size(),steps[progress.step][0]]
	prompt.text = instruction()
	next.text = "Finish" if progress.step+1==steps.size() else "Next"
	next.disabled = not done
	demo.visible = not done
	demo.text = "Play" if progress.lesson==0 and progress.step==3 else ("Run trial" if progress.lesson==2 and progress.step==3 else "Show me")


func advance():
	if not progress or not done_step():
		return
	if progress.step+1==STEPS[progress.lesson].size():
		if not ed.doc.check():
			ed.notice(ed.doc.issue,true)
			return
		var completed = Game.get_meta("academy_completed",[]).duplicate()
		if progress.lesson not in completed:
			completed.append(progress.lesson)
		Game.set_meta("academy_completed",completed)
		var name = NAMES[progress.lesson]
		end()
		ed.notice(name+" complete. Save to keep this draft or open Help for another lesson.")
		return
	progress.step += 1
	if progress.lesson==1:
		ed.choose(["steel","raven","relief","steel","assault"][progress.step])
	refresh()


func balanced():
	if progress.get("trial",false) and progress.lesson==2:
		progress.balanced = true
		refresh()


func demonstrate():
	if not progress or done_step():
		return
	ed.unfocus()
	ed.plot.cancel()
	ed.mode("")
	var d = ed.doc
	var g = d.plan.groups
	var i = progress.step
	var before = d.snapshot()
	var p = Vector2(-300,1950)
	if progress.lesson==0:
		var f = _group("f4")
		var herd = _group("beta_mixed")
		if i>0 and not f or i==2 and not herd:
			ed.notice("Restore the missing group with Undo or restart the lesson in Help.",true)
			return
		match i:
			0:
				if f:
					g[f].count = 2
					if f not in d.plan.start.takeover:
						d.plan.start.takeover.append(f)
				else:
					d.place("f4",p)
					before = d.snapshot()
			1:
				var at = d.point(g[f].at)
				var spawn = at+Vector2(0,-1200 if at.y>-14500 else 1200)
				if herd:
					g[herd].at = d.coords(spawn)
				else:
					d.place("beta_mixed",spawn)
					before = d.snapshot()
			2:
				g[herd].orders.append({"do":"advance","to":d.coords(d.point(g[f].at))})
				d.selected = herd
			3:
				ed.play()
				return
	elif progress.lesson==1:
		if not (g.has("steel") and g.has("raven") and g.has("relief") and g.has("assault")):
			ed.notice("Restore the lesson groups with Undo or restart in Help.",true)
			return
		match i:
			0: g.steel.formation="wedge"
			1:
				for to in [[-100,1670],[-550,1770]]:
					if g.raven.orders.filter(func(o): return o.do=="move").size()<2:
						g.raven.orders.insert(0,{"do":"move","to":to})
			2: g.relief.arrival_s=45
			3:
				var goals = d.plan.objectives.filter(func(o): return o.group=="steel")
				if goals:
					goals[0].seconds=1800
				else:
					d.plan.objectives.append({"id":d.unique("hold",d.plan.objectives.map(func(o): return o.id)),"type":"protect","group":"steel","min_alive":1,"seconds":1800})
			4:
				g.assault.erase("lasers")
				g.assault.repeat_s=60
	else:
		if not g.has("steel") or i==2 and not _stage():
			ed.notice("Restore the convoy or the stage event with Undo, or restart in Help.",true)
			return
		var id = d.unique("event",d.plan.events.map(func(e): return e.id))
		match i:
			0:
				if not g.steel.orders.is_empty() and g.steel.orders.back().do=="wait":
					g.steel.orders.back().seconds=24
				else:
					g.steel.orders.append({"do":"wait","seconds":24})
			1: d.plan.events.append({"id":id,"when":"route","source":"steel","action":"stage","cue":"evacuate","text":"Loading complete. Release the convoy."})
			2: d.plan.events.append({"id":id,"after":_stage(),"when":"time","value":1,"action":"win","cue":"convoy_safe"})
			3:
				ed.workshop._trial()
				return
			4:
				if ed.trial_result:
					ed.workshop._balance()
				else:
					ed.workshop._scale(0.8)
				return
	d.record(before)
	ed.after(true)
	ed.plot.fit()
