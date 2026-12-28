"""Trailer v4: Gemini QC of recorded lines (record.mjs output) from an audition reel.
    python tools/trailer/radio_qc.py <lines.json> <reel.mp4> <key.txt>
key.txt: audition_reel.py's table (TAKE NN  <id>[_tN].wav). Prints Gemini's verdicts."""
import json
import os
import re
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
data = json.load(open(sys.argv[1], encoding="utf8"))
lines = {l["id"]: l for l in data["lines"]}
brief = []
for row in open(sys.argv[3], encoding="utf8"):
    m = re.match(r"(TAKE \d+)\s+(\S+)\.wav", row.strip())
    if not m:
        continue
    lid = re.sub(r"_t\d+$", "", m.group(2))
    l = lines[lid]
    who = l.get("sp") or l.get("voice")
    brief.append("%s: [%s, %s] %s | %s | delivery: %s" % (m.group(1), who, l.get("chain", "radio"), l["ja"], l.get("en", ""), l.get("tags", "")))
prompt = ("You are the dialogue QC for an anime mecha war game trailer (Japanese military radio, like Muv-Luv). Each card "
          "TAKE NN plays one recorded line (radio-processed, some over gunfire, some through a ship's loudspeaker). The script "
          "for each take is below. For EVERY take give one line: TAKE NN: PASS or REJECT, a score 0-10 for urgency/believability "
          "as tense military procedure, and a few words. REJECT a take that is slow, dopey, sleepy, giggly, sing-song, hammy, "
          "says different or garbled words, cuts off, or reads English instead of Japanese. Be strict; we will re-record rejects.\n\n"
          + "\n".join(brief))
r = subprocess.run(["node", os.path.join(ROOT, "tools/gpt-room/video_review.mjs"), sys.argv[2], prompt], capture_output=True, text=True, encoding="utf8")
print(r.stdout or r.stderr)
