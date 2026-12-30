Q4XP Crew Callouts 1.1 for the FlyJSim Q4XP / Dash 8 Q400 (X-Plane 12)
By Thorbjoern Schoenbeck (tristan2202 on X-Plane.org)
For flight simulation only. Free for non-commercial use, see LICENSE.txt.

YOU NEED
- X-Plane 12
- FlyJSim Q4XP (tested with 1.39.3)
- FlyWithLua NG+ 2.9 or newer
- Optional: BetterPushback

INSTALL
1. Copy the whole q4xp_callouts folder into
   X-Plane 12\Resources\plugins\FlyWithLua\Scripts\
   Keep the folder as it is, and do not move q4xp_callouts.lua out of it.
2. Restart X-Plane, or use "Reload all Lua script files" in the FlyWithLua menu.

UPDATE
- Use SkunkCrafts Updater: it lists this add-on as "Q4XP Crew Callouts".
- Or download the new version and replace the files. To keep your settings, do not
  delete settings.txt.

REMOVE
- Delete the q4xp_callouts folder.

BEFORE YOU FLY
- Pilot monitoring calls start when you line up: engines running, FLIGHT/TAXI switch
  in FLIGHT, and strobes or landing lights on; or at takeoff power. They stop after
  the landing roll.
- V1 and Rotate: the aircraft does not share its speed bugs, so the script calculates
  V1 and VR from weight, flaps (5, 10 or 15), temperature and altitude. Let the
  aircraft set its own speeds, open the settings and compare. If they differ, correct
  them there for this flight.
- One hundred above / Minimums: set DH or MDA with the captain's knob as usual. The
  script counts the knob and shows both values in the settings. If you reload the
  scripts during a flight, check them there.
- ALT SEL: this autopilot only levels off when ALT SEL is armed. After you change the
  altitude you hear "Altitude set and armed", or "Altitude not armed" if ALT SEL is
  still missing after a few seconds, or was switched off.
- "Autopilot disengaged" has its own warning tone, because the aircraft has none.
- Altitude and localizer warnings need the flight director or the autopilot on.
- "Stable" at 1,000 ft: gear down, flaps 15 or 35, less than 1,300 ft/min down, and on
  an ILS less than one dot off. Otherwise: "Unstable, go around". Speed is not checked.
- "Disarm doors" after landing: set the parking brake and shut down the engines.
- Boarding complete: comes a minute after the payload has stopped increasing, or when
  the cabin doors close. Loading only fuel does not trigger it.
- If you use another first officer script that speaks, some calls will come twice.

SETTINGS
In X-Plane, open
    Plugins > Q4XP Crew Callouts settings
(Or, if it is not there: Plugins > FlyWithLua > FlyWithLua Macros.)
You can also give the command FlyWithLua/Q4XP_callouts/settings a key or button.

Always on: takeoff, flaps and gear, altitude set / not armed, 1,000 to go, autopilot
disengaged, transition altitude, ILS captured and landing.
You can switch these on or off: autopilot mode changes, the disconnect tone, climb /
cruise / maximum power set, speed set, heading set (off by default), localizer and
glide slope alive, 10,000 ft lights, stable / unstable, V1 and Rotate, minimums,
altitude and localizer deviations, and cabin announcements.
You can also choose the voice, how early V1 is called, the acceleration altitude, and
the transition altitude (automatic = 18,000 ft in North America, 5,000 ft elsewhere).

Optional, off by default: call BetterPushback automatically. The tug comes when the
beacon is on, the APU is running, all doors are closed and the engines are off.
BetterPushback opens its planner once the tug is connected.

Changes work at once and are saved in Scripts/q4xp_callouts/settings.txt.
You can edit that file by hand: save it, then reload the scripts. Delete it to go back
to the defaults. Updates do not overwrite it.

OTHER VOICES
Put your own WAV files, with the same file names, into a new folder, such as
    q4xp_callouts/voices/canadian/
The file names are the ones in voices/british.
VOICE_BY_LIVERY in the script links words in the livery folder name to a voice folder.
Clips that a voice does not have are taken from the British set.
British, German and North American crews are included. All speak English.
- German: Airberlin, Austrian and Eurowings liveries
- North American: Alaska, Horizon, Jazz, Air Canada, Porter, WestJet Encore and United
- British: all others
You can also choose a crew in the settings.

PROBLEMS
Search for "Q4XP callouts" in X-Plane's Log.txt. Each call is listed there.
"Q4XP callouts 1.1 loaded" means that the script is running.

KNOWN LIMITS
- V1 and VR match the aircraft's own speeds in all 17 test readings (19.5 to 29 t, up to
  5,400 ft, 1 to 49 C). In other conditions they are an estimate. Extra speed for icing is not included.
- The transition altitude is a general value, not the one of the airport.
- The calls follow published Q400 procedures where possible. Airlines differ.

CHANGES
1.1  North American crew. "Welcome" and "Arm doors" no longer come too early when the
     doors are closed and opened again before boarding.
1.0  First release

CREDITS
- Voices: AI-generated with ElevenLabs. They are not real crew members.
- The script was written with AI assistance.
- Works with the FlyJSim Q4XP, FlyWithLua NG+ and BetterPushback. None of them is
  included, and no files, images or sounds from the aircraft are used.
Not affiliated with or endorsed by FlyJSim, De Havilland Canada, Bombardier, ElevenLabs
or any airline. Airline names are only used to match a voice to a livery.
