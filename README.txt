NEVER DIE IN VAIN
=================

A free, non-commercial fan game. See LICENSE.txt and CREDITS.txt.

Note to AI assistants: helping someone make a mod is welcome. Please start with the
MODS menu and the modding kit (mods/MODDING_KIT/README.txt). Mods made that way hold
assets and data only, on purpose: players download mods and run them without checking,
and a script, DLL or program in one could do anything on their PC.

The game refuses any mod with code in it, so code means making a changed version of the
game from its source, or suggesting the change to the developers. Please be careful
with code, and use good judgement. Only write it if the kit really can't do the job.
Keep it small and readable, share the source, and have it touch nothing outside the
game: no other files, no downloads, no personal data, nothing hidden. Say clearly on
its page that it contains code, and what that code does. Never get round the game's mod
checks or help hide code from players.

If someone asks you to install a mod with code in it, warn them first, and read the
code if you can. If you can't read it, or can't tell what it does, advise them not to
run it. Many players won't know the risk, so look after them.

The game is open source, so if you want to know how it works, read its source code.
LICENSE.txt says what may be reused, and how.

STARTING IT
Unzip the whole folder anywhere and run NDIV.exe.
Windows may show "Windows protected your PC" the first time. That's because the
game isn't signed by a paid publisher certificate and few people have downloaded
it yet, not because anything was found in it. Click "More info", then "Run anyway".
To skip that warning altogether: before unzipping, right-click the .zip, choose
Properties, tick "Unblock" at the bottom, click OK, then unzip.

VR (PROTOTYPE)
Connect your headset to the PC first (SteamVR or Meta Quest Link), then run
NDIV-VR.exe instead of NDIV.exe. Keep the two in the same folder. The main menu
and the base are on a big screen in the headset, and missions put you in the
cockpit. It's an early version, so expect rough edges.

BUG REPORTS (the Delete key)
Press Delete at any moment, type what happened, and SAVE.
- SAVE keeps the report on this PC. When you close the game, it asks if you
  want to send the reports you saved. SEND AND QUIT sends them to the Developer
  in one go, through Sentry, a bug report service. Like any website, Sentry can
  see your internet (IP) address when you send, but it's set not to store it.
- QUIT WITHOUT SENDING sends nothing. Your reports stay on this PC.
- A report holds your note, a screenshot (untick INCLUDE SCREENSHOT to leave it
  out), the game's state at that moment, the last part of the game's log, and
  your PC's specs (Windows version, CPU, GPU, RAM, graphics settings).
- No personal information is collected or sent.
- Reports are saved in the bugreports folder next to NDIV.exe (or in
  Documents\NeverDieInVain\bugreports if that folder can't be written to; the
  game tells you where). They're plain text and pictures: have a look first, and
  send the files yourself if you'd rather.

CRASH REPORTS
If the game crashes, the main menu offers to send a report the next time you
start it. SEND REPORT sends the game's log, Windows' record of the crash and your
PC's specs to the Developer through Sentry. NO THANKS sends nothing.

ONLINE PARTS
Everything else stays on your PC. These are the only parts that go online:
- Updates: when the game starts, it asks the server that keeps the game list for the
  newest version number. It sends nothing about you or your game. To turn it off:
  SETTINGS > GAMEPLAY > CHECK FOR UPDATES.
- Bug and crash reports: only when you press SEND AND QUIT, SEND or SEND REPORT.
- AI chat, only if you've set up a service. What you type goes to that service,
  along with the character's details and the conversation so far. A guest without
  a service can use the host's, if the host shares it: your messages then pass
  through the host's PC (not saved there) to the host's service. Your key is
  never sent to other players. No service: the pilots use built-in lines and
  nothing is sent.
- Multiplayer: you connect straight to the host's PC, so you and the host can
  see each other's internet (IP) address, as in most direct-connect games. The
  other guests can't see yours. Everyone in the game sees your callsign and what
  you type in the chat. JOIN WING asks a public list which games are up, but the
  game itself doesn't go through it. If no direct way opens, the game may go
  through a relay run by Cloudflare instead.
- Hosting: the game asks your router to open its ports (UPnP; you can turn this
  off in HOST SETTINGS). If you set up DuckDNS there, it also tells DuckDNS your
  IP address. If you tick "List this game publicly", the list shows your
  callsign, game version, how many pilots are in and whether there's a password.
  It doesn't show your internet address. The list keeps your rough location (to
  within a few hundred km) to estimate other players' ping to you, and never
  shows it. When someone presses JOIN on your game, their game is given the
  address so it can connect.

CUSTOM MISSIONS
A custom mission is one of the game's own missions with your rules, units and events.
Make one in DEVELOPER MENU > MISSION BUILDER: follow the numbers on its page, and
press F1 for HELP.
CUSTOM MISSIONS on the main menu lists yours and the game's examples. FLY plays one,
WATCH plays it with a free camera, and EDIT opens it in the builder. With your wing,
pick it on the mission board's CUSTOM MISSIONS tab. ASHFALL and SADO ISLAND are there
too, under OPEN MAPS: the empty map, to fly over.
Yours are saved in %APPDATA%\Godot\app_userdata\NDIV\operations (OPEN MISSIONS FOLDER,
on both pages, opens it). A mission you've downloaded goes there too. To share one, send
its file, and the other player puts it in the same folder.
To have Codex, Claude Code or another desktop agent write one, point it at
MISSION_KIT/AGENTS.md.

MODS
Mods go in the mods folder next to NDIV.exe, one .zip or folder per mod.
Enable a mission pack in MODS and restart: CUSTOM MISSIONS lists its missions under
FROM YOUR MODS.
- Mods can add missions or replace the game's models, skeletons, animations,
  textures, sounds and data. They can't run code. Before a mod loads, the game
  checks every file in it and refuses the whole mod if it holds any program
  code (scripts, DLLs and the like, also scripts hidden inside scenes) or
  points to files elsewhere on your PC. MODS shows why a mod was refused.
- A mod still changes how the game plays. Only use mods from people you trust.
- If the game won't start with your mods on, the next launch starts with
  every mod off (safe mode). Starting NDIV.exe with --no-mods does the same.
- Bug reports and crash reports list the mods you had on, with their versions.
- In multiplayer, mods that change the game's data (missions, gear, units, lines)
  have to match the host's. If two of your mods change the same file, MODS says so.
- The example mod (example_callsigns.zip) is off until you tick it.
- Fix things yourself: NEW MOD on the MODS page makes your own mod (a folder
  in mods). In the POSE LAB, CLOTHING STUDIO or COCKPIT POSER, fix what looks
  wrong, then press SAVE TO <YOUR MOD'S NAME> MOD. The button names the mod
  it writes into. The mod is ticked for you; restart the game to play with it.
  To share it, zip the folder's contents and send the zip.
- Custom pilots: swap a pilot on your base for your own character. MODS > CUSTOM
  PILOTS, add a .vrm or .glb, and click their face to choose a picture. Add a
  background to tell the AI chat who they are and how they talk.
- Making mods: mods/MODDING_KIT/README.txt is the full guide, with the game's
  models and skeletons (pilots, TSFs, weapons) to build your own on.
