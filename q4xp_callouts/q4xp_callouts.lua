-- FlyJSim Q4XP (Dash 8 Q400): pilot monitoring callouts and cabin announcements
-- Version 1.1. For X-Plane 12 and FlyWithLua NG+ 2.9 or newer.
-- Copyright (c) 2026 Thorbjoern Schoenbeck. Free for non-commercial use.
--
-- It only reads values from the aircraft. The one command it can send is the optional
-- call to BetterPushback.
--
-- Install: copy the whole q4xp_callouts folder into FlyWithLua/Scripts.
-- A clip that is missing in a voice is taken from the default voice. If it is missing there
-- too, X-Plane speaks the text, or nothing is said.
--
-- Settings: X-Plane menu Plugins > Q4XP Crew Callouts settings
-- They are saved in FlyWithLua/Scripts/q4xp_callouts/settings.txt
--
-- The aircraft does not publish V1, VR and the minimums. The script works them out, see below.

if not string.find(AIRCRAFT_FILENAME or "", "Q4XP") then return end
if Q4XP_CALLOUTS_RUNNING then
    logMsg("Q4XP callouts: found twice, please delete the second q4xp_callouts.lua")
    return
end
Q4XP_CALLOUTS_RUNNING = true

-- this script's own folder
local HOME = SCRIPT_DIRECTORY .. "q4xp_callouts/"
if SCRIPT_SUBDIRECTORY and SCRIPT_SUBDIRECTORY ~= "" and CURRENT_SCRIPT_DIRECTORY then HOME = CURRENT_SCRIPT_DIRECTORY end

---------------------------------------------------------------------------- settings
local DEFAULT_VOICE = "british"
-- Words to look for in the name of the livery folder, and the voice folder to use.
-- Whole words only; capitals, _ and - do not matter. Folders that do not exist use the default voice.
local VOICE_BY_LIVERY = {
    ["airberlin"] = "german", ["austrian"] = "german", ["eurowings"] = "german",
    ["wideroe"] = "scandinavian", ["icelandair"] = "scandinavian",
    ["flybe"] = "british", ["british european"] = "british",
    ["alaska"] = "american", ["horizon"] = "american", ["jazz"] = "american", ["air canada"] = "american",
    ["porter"] = "american", ["encore"] = "american", ["westjet"] = "american", ["united"] = "american",
}
local AFTER_TAKEOFF_S  = 75          -- time after liftoff for "stay seated"
local DEVIATION_REPEAT_S = 30        -- the same deviation call at most once in this time
local CAPTAIN_ALT_FT   = 15000       -- captain's announcement: above this altitude, or this
local CAPTAIN_AFTER_S  = 600         -- time after liftoff, with the seat belt sign off
local BELTS_DELAY_S    = 8           -- time between the seat belt switch and the announcement in flight
local ALT_SET_S        = 1.5         -- the altitude knob has stopped for this time
local NOT_ARMED_S      = 4           -- time to press ALT SEL before "altitude not armed"
local NOT_ARMED_AGAIN_S = 15         -- reminder, once

-- Optional calls: key in settings.txt, default, label in the window, clips, group.
-- Calls that are not listed are always on.
local OPTIONS = {
    { "autopilot",    true,  "Autopilot engaged and mode changes",
      "ap_engaged sel_vs sel_ias sel_hdg alt_hold alt_captured nav_captured vorloc_captured "
      .. "go_around_mode arm_nav arm_app", "calls" },
    { "ap_tone",      true,  "Tone before \"Autopilot disengaged\"", "ap_tone", "calls" },
    { "power",        true,  "Climb, cruise and maximum power set", "clb_power_set cruise_power_set max_power_set", "calls" },
    { "speed_set",    true,  "\"Speed set\" (IAS mode)", "spd_set", "calls" },
    { "heading_set",  false, "\"Heading set\"", "hdg_set", "calls" },
    { "alive",        true,  "Localizer and glide slope alive", "loc_alive gs_alive", "calls" },
    { "lights_10000", true,  "10,000 feet, lights out / lights on", "ten_thousand_climb ten_thousand_descent", "calls" },
    { "stable",       true,  "1,000 feet: stable / unstable, go around", "stable_1000 unstable_1000", "calls" },
    { "v_speeds",     true,  "\"V1\" and \"Rotate\"", "to_v1 to_rotate to_v1_rotate", "calls" },
    { "minimums",     true,  "\"One hundred above\" and \"Minimums\"", "one_hundred_above minimums", "calls" },
    { "deviations",   true,  "Altitude and localizer deviations", "dev_altitude dev_localizer", "calls" },
    { "cabin",        true,  "Cabin announcements", "boarding_complete", "cabin" },   -- and everything that starts with pa_
    { "safety_demo",  true,  "Safety demonstration", "pa_safety_demo", "cabin2" },
    { "captain",      true,  "Captain's announcements", "pa_captain_cruise pa_go_around", "cabin2" },
    { "speak_missing", true, "Let X-Plane speak calls that have no sound file", "", "voice" },
    { "pushback",     false, "Call BetterPushback: beacon on, APU running, all doors closed", "", "other" },
}
local ALWAYS_ON = "Always on: takeoff, flaps and gear, altitude set / not armed, 1,000 to go,\n"
    .. "autopilot disengaged, transition altitude, ILS captured and landing."

-- voice: "auto" follows the livery, or the name of a voice folder
-- v1_lead: call V1 this many knots early; accel_alt: feet above the runway; transition_alt: feet, 0 = 18000 in North America, else 5000
local DEFAULTS = { voice = "auto", v1_lead = 4, accel_alt = 1000, transition_alt = 0 }
local OPTION_OF = {}                   -- clip name -> key
for _, o in ipairs(OPTIONS) do
    DEFAULTS[o[1]] = o[2]
    for clip in string.gmatch(o[4] or "", "%S+") do OPTION_OF[clip] = o[1] end
end

local SETTINGS_FILE = HOME .. "settings.txt"
local set = {}

local function save_settings()
    local f = io.open(SETTINGS_FILE, "w")
    if not f then logMsg("Q4XP callouts: cannot write " .. SETTINGS_FILE) return end
    f:write("# Q4XP Crew Callouts settings. Easier to change in the sim:\n")
    f:write("# Plugins > Q4XP Crew Callouts settings\n")
    f:write("# Delete this file to go back to the defaults.\n")
    for _, o in ipairs(OPTIONS) do f:write(o[1], " = ", tostring(set[o[1]]), "\n") end
    f:write("# auto, or the name of a voice folder\nvoice = ", set.voice, "\n")
    f:write("# knots before V1, 0 to 10\nv1_lead = ", tostring(set.v1_lead), "\n")
    f:write("# acceleration altitude, feet above the runway\naccel_alt = ", tostring(set.accel_alt), "\n")
    f:write("# feet, 0 = automatic\ntransition_alt = ", tostring(set.transition_alt), "\n")
    f:close()
end

local function reset_settings()
    for key, value in pairs(DEFAULTS) do set[key] = value end
end

local function load_settings()
    reset_settings()
    local f = io.open(SETTINGS_FILE, "r")
    if not f then save_settings() return end
    for line in f:lines() do
        local key, value = string.match(line, "^%s*([%w_]+)%s*=%s*(.-)%s*$")
        local kind = type(DEFAULTS[key or ""])
        if kind == "boolean" and (value == "true" or value == "false") then set[key] = value == "true" end
        if kind == "number" and tonumber(value) then set[key] = tonumber(value) end
        if kind == "string" and string.match(value, "^[%w_%- ]+$") then set[key] = value end
    end
    f:close()
    set.v1_lead = math.max(0, math.min(10, math.floor(set.v1_lead)))
    set.accel_alt = math.max(400, math.min(3000, math.floor(set.accel_alt)))
    set.transition_alt = math.max(0, math.min(20000, math.floor(set.transition_alt)))
end
load_settings()

---------------------------------------------------------------------------- texts (fallback speech)
local TEXT = {
    to_power_set_af = "Autofeather armed, power set",
    to_power_set = "Power set",
    to_80 = "Eighty knots",
    to_v1 = "V 1",
    to_rotate = "Rotate",
    to_v1_rotate = "V 1, rotate",
    positive_rate = "Positive rate",
    gear_up_lights_out = "Gear up, lights out",
    accel_altitude = "Acceleration altitude",
    flaps_zero = "Flaps zero",
    clb_power_set = "Climb power set",
    cruise_power_set = "Cruise power set",
    max_power_set = "Max power set",
    transition_altitude = "Transition altitude",
    baro_std_set = "One zero one three set, cross-checked",
    transition_level = "Transition level",
    ten_thousand_climb = "Ten thousand feet, lights out",
    ten_thousand_descent = "Ten thousand feet, lights on",
    alt_set_armed = "Altitude set and armed",
    alt_not_armed = "Altitude not armed",
    to_go_armed = "One thousand to go, altitude armed",
    to_go_not_armed = "One thousand to go, altitude not armed",
    flaps_5 = "Flap five, indicating",
    flaps_10 = "Flap ten, indicating",
    flaps_15 = "Flap fifteen, indicating",
    flaps_35 = "Flap thirty-five, indicating",
    gear_down = "Gear down, three green",
    loc_alive = "Localizer alive",
    gs_alive = "Glide slope alive",
    stable_1000 = "One thousand, stable",
    unstable_1000 = "Unstable, go around",
    spoilers_deployed = "Spoilers deployed",
    no_spoilers = "No spoilers",
    ldg_60 = "Sixty knots",
    one_hundred_above = "One hundred above",
    minimums = "Minimums",
    dev_altitude = "Altitude",
    dev_localizer = "Localizer",
    ap_engaged = "Autopilot engaged",
    ap_disengaged = "Autopilot disengaged",
    sel_ias = "I A S selected",
    sel_vs = "Vertical speed selected",
    sel_hdg = "Heading selected",
    alt_hold = "Altitude hold",
    alt_captured = "Altitude captured",
    nav_captured = "Nav captured",
    arm_nav = "Nav armed",
    arm_app = "Approach armed",
    vorloc_captured = "V O R captured",
    loc_captured = "Localizer captured",
    gs_captured = "Glide slope captured",
    go_around_mode = "Go-around mode",
    spd_set = "Speed set",
    hdg_set = "Heading set",
    pa_welcome = "Cabin: welcome on board",
    pa_arm_doors = "Cabin crew, arm doors and cross-check",
    pa_safety_demo = "Cabin: safety demonstration",
    pa_seats_takeoff = "Cabin crew, please be seated for takeoff",
    pa_after_takeoff = "Cabin: please stay seated",
    pa_belts_off = "Cabin: seat belt sign is off",
    pa_descent = "Cabin: we have started our descent",
    pa_prepare_landing = "Cabin crew, prepare for landing",
    pa_after_landing = "Cabin: welcome, please stay seated",
    pa_disarm_doors = "Cabin crew, disarm doors and cross-check",
    pa_goodbye = "Cabin: thank you and goodbye",
    pa_captain_cruise = "Captain: well on our way",
    pa_turbulence = "Cabin: seat belt sign is on",
    pa_seats_landing = "Cabin crew, please be seated for landing",
    pa_go_around = "Captain: we are going around",
    boarding_complete = "Captain, boarding is complete",
}

---------------------------------------------------------------------------- reading values
local tables, missing = {}, {}

-- A missing dataref would stop every Lua script, so each one is checked first.
local function read(name, index, fallback)
    local t = tables[name]
    if t == nil then
        if XPLMFindDataRef(name) == nil then
            if not missing[name] then
                missing[name] = true
                logMsg("Q4XP callouts: dataref not found: " .. name)
            end
            return fallback
        end
        t = dataref_table(name)
        tables[name] = t
    end
    return tonumber(t[index or 0]) or fallback
end

local Q, M, LIT = "FJS/Q4XP/", "FJS/Q4XP/Manips/", "FJS/Q4XP/Annunciators/Advisory_Lit"
local C2 = "sim/cockpit2/"

local clock = 0                        -- own clock, stops when the sim is paused
local loc_seen, gs_seen = -100, -100

local function both(name, pick, fallback) return pick(read(name, 0, fallback), read(name, 1, fallback)) end
local function lights(first, last, pick)       -- several positions of the advisory lights
    local result = read(LIT, first, 0)
    for i = first + 1, last do result = pick(result, read(LIT, i, 0)) end
    return result
end

-- The meaning of the FMA numbers was worked out from test flights:
-- pitch_act 1 pitch hold, 2 IAS, 3 VS, 4 altitude capture, 5 ALT, 6 takeoff / go-around, 7 glide slope capture, 8 glide slope
-- roll_act  3 wings level, 4 HDG, 8 localizer capture, 9 localizer, 17 NAV from the FMS
-- roll_arm, pitch_arm  2 = localizer or VOR / glide slope armed
local function read_all()
    local v = {}
    v.ias     = read(C2 .. "gauges/indicators/airspeed_kts_pilot", 0, 0)
    v.alt     = read(C2 .. "gauges/indicators/altitude_ft_pilot", 0, 0)
    v.weight  = read("sim/flightmodel/weight/m_total", 0, 0) / 1000       -- tonnes
    v.oat     = read(C2 .. "temperature/outside_air_temp_degc", 0, 15)
    v.press_alt = read(Q .. "PlgnXfr/ADC_Pressure_Altitude", 0, 0)
    v.ra      = read(C2 .. "gauges/indicators/radio_altimeter_height_ft_pilot", 0, 0)
    v.vs      = read("sim/flightmodel/position/vh_ind_fpm", 0, 0)
    v.gs      = read("sim/flightmodel2/position/groundspeed", 0, 0) * 1.944
    v.ground  = read("sim/flightmodel/failures/onground_any", 0, 1) > 0
    v.power   = read(Q .. "misc/PowerHandleAll", 0, 0)                  -- about 0.75 in the takeoff detent
    v.torque  = both("sim/flightmodel/engine/ENGN_TRQ", math.min, 0)
    v.props   = read(Q .. "misc/PropHandleAll", 0, 0)                   -- 1 MAX, 0.75 = 900, 0.5 = 850
    v.autofeather = read(LIT, 97, 0) > 0
    v.pitch   = read(Q .. "FMA/pitch_act", 0, 0)
    v.roll    = read(Q .. "FMA/roll_act", 0, 0)
    v.pitch_arm = read(Q .. "FMA/pitch_arm", 0, 0)
    v.roll_arm  = read(Q .. "FMA/roll_arm", 0, 0)
    v.alt_arm = read(Q .. "FMA/alt_arm", 0, 0) > 0
    v.alt_sel = math.floor(read("sim/cockpit/autopilot/altitude", 0, 0) / 100 + 0.5) * 100
    v.ap      = read(Q .. "Annunciators/APArrow_Lit", 0, 0) > 0
    v.fd      = read(C2 .. "autopilot/flight_director_mode", 0, 0) > 0 or v.ap
    v.spd_sel = read("sim/cockpit/autopilot/airspeed", 0, 0)
    v.hdg_sel = read(C2 .. "autopilot/heading_dial_deg_mag_pilot", 0, 0)
    v.baro    = read(C2 .. "gauges/actuators/barometer_setting_in_hg_pilot", 0, 29.92)
    v.lever   = read(C2 .. "controls/flap_handle_request_ratio", 0, 0)  -- 0.25 / 0.5 / 0.75 / 1 = flaps 5 / 10 / 15 / 35
    v.flap    = read(C2 .. "controls/flap_handle_deploy_ratio", 0, 0)
    v.gear    = read(M .. "GearDeployHandle_Ctl", 0, 1) > 0.5
    v.gear_ok = lights(73, 75, math.min) > 0
    v.gear_lights = math.max(lights(70, 72, math.max), lights(73, 75, math.max), lights(76, 78, math.max)) > 0
    v.spoiler = math.min(read("sim/flightmodel2/wing/spoiler1_deg", 2, 0), read("sim/flightmodel2/wing/spoiler1_deg", 3, 0))
    v.belts   = read(M .. "TwoSwitch_Anim", 34, 0) ~= 0 and 1 or 0
    local acol = read(M .. "TwoSwitch_Anim", 23, 0)                     -- 1 strobe, -1 beacon, 0 off
    v.beacon  = acol ~= 0
    v.strobe  = acol > 0.5
    v.landing = math.max(read(M .. "TwoSwitch_Anim", 16, 0), read(M .. "TwoSwitch_Anim", 17, 0)) > 0
    v.flight  = read(M .. "TwoSwitchLock_Anim", 5, 0) > 0.5             -- FLIGHT/TAXI switch
    v.engines = both("sim/flightmodel2/engines/engine_is_burning_fuel", math.min, 0) > 0
    v.engines_off = both("sim/flightmodel2/engines/engine_is_burning_fuel", math.max, 0) == 0
        and both(C2 .. "engine/indicators/N1_percent", math.max, 0) < 30
    v.lineup  = v.engines and v.flight and (v.strobe or v.landing)
    v.park_brake = read(M .. "ParkingBrakeHandle_Anim", 0, 0) > 0.5
    v.apu     = read(C2 .. "electrical/APU_running", 0, 0) >= 1
    v.cabin_open = math.max(read(M .. "CabinMainDoor_Anim", 0, 0), read(M .. "CabinDoors_Anim", 0, 0),
                            read(M .. "CabinDoors_Anim", 1, 0), read(M .. "CabinDoors_Anim", 2, 0)) > 0.01
    v.any_open   = v.cabin_open or read(M .. "CargoDoor_Anim", 0, 0) > 0.01
    v.payload = read("sim/flightmodel/weight/m_fixed", 0, 0)
    -- the needles of NAV 2 only when NAV 2 is the captain's source
    local nav = read(Q .. "AutoFlight/NAV_SOURCE_SELECTED_Pilot", 0, 1) == 2 and "nav2" or "nav1"
    v.hdef    = read(C2 .. "radios/indicators/" .. nav .. "_hdef_dots_pilot", 0, 0)
    v.vdef    = read(C2 .. "radios/indicators/" .. nav .. "_vdef_dots_pilot", 0, 0)
    -- without a signal the needles read exactly 0; a centred needle does so only briefly
    if v.hdef ~= 0 then loc_seen = clock end
    if v.vdef ~= 0 then gs_seen = clock end
    v.loc_ok  = clock - loc_seen < 60
    v.gs_ok   = clock - gs_seen < 60
    -- ILS frequencies are 108.10 to 111.95 with an odd first decimal
    local f   = read(C2 .. "radios/actuators/" .. nav .. "_frequency_hz", 0, 0)
    v.ils     = f >= 10810 and f <= 11195 and math.floor(f / 10) % 2 == 1
    return v
end

---------------------------------------------------------------------------- DH and MDA
-- The aircraft does not publish the minimums, but the knob on the captain's ICP can be counted:
-- it starts at 0 and moves 0.01 per foot of DH and 0.005 per foot of MDA (found by testing).
-- The counts are saved, so that reloading the scripts does not lose them.
local MIN_FILE = HOME .. "minimums.txt"
local PER_FOOT = { DH = 0.01, MDA = 0.005 }
local MIN_STEP = { DH = 5, MDA = 10 }
local minima = { DH = 0, MDA = 0, known = false }
local min_knob, min_save_at = nil, nil

local function save_minima()
    min_save_at = nil
    local f = io.open(MIN_FILE, "w")
    if not f then return end
    f:write(string.format("%.4f %.2f %.2f\n", min_knob or 0, minima.DH, minima.MDA))
    f:close()
end

local function track_minima()
    if XPLMFindDataRef(M .. "CndKnobs_Ctl") == nil then return end
    local knob = read(M .. "CndKnobs_Ctl", 2, 0)
    minima.mode = read(M .. "KnobWDetent_Ctl", 9, 0) > 0.5 and "MDA" or "DH"
    if min_knob == nil then
        if math.abs(knob) < 0.001 then minima.known = true       -- aircraft freshly loaded
        else                                                     -- scripts reloaded: continue from the saved counts
            local f = io.open(MIN_FILE, "r")
            local k, dh, mda = string.match(f and f:read("*a") or "", "^(%S+) (%S+) (%S+)")
            if f then f:close() end
            if tonumber(k) and tonumber(dh) and tonumber(mda) and math.abs(tonumber(k) - knob) < 0.002 then
                minima.DH, minima.MDA, minima.known = tonumber(dh), tonumber(mda), true
            end
        end
        min_knob = knob
    elseif math.abs(knob - min_knob) > 0.0001 then
        minima[minima.mode] = math.max(0, minima[minima.mode] + (knob - min_knob) / PER_FOOT[minima.mode])
        min_knob, min_save_at = knob, os.clock() + 2
    end
    if min_save_at and os.clock() >= min_save_at then save_minima() end
end

local function minimum(mode)               -- in whole knob steps, without rounding errors
    return math.floor(minima[mode] / MIN_STEP[mode] + 0.5) * MIN_STEP[mode]
end

---------------------------------------------------------------------------- voices and sound
local ROOT = HOME .. "voices/"
local voice, livery = DEFAULT_VOICE, nil
local clips = {}                       -- file path -> { id, seconds } or false

local function wav_seconds(data)
    local function u32(p)
        local a, b, c, d = string.byte(data, p, p + 3)
        return d and a + b * 256 + c * 65536 + d * 16777216 or 0
    end
    local pos, rate = 13, nil
    while pos + 8 <= #data do
        local id, size = string.sub(data, pos, pos + 3), u32(pos + 4)
        if id == "fmt " then rate = u32(pos + 16) end
        if id == "data" then return rate and rate > 0 and size / rate or 2 end
        pos = pos + 8 + size + size % 2
    end
    return 2
end

local function load_clip(path)
    if clips[path] == nil then
        clips[path] = false
        local f = io.open(path, "rb")
        if f then
            local seconds = wav_seconds(f:read(4096) or "")
            f:close()
            clips[path] = { id = load_fmod_sound(path), seconds = seconds }
        end
    end
    return clips[path]
end

local function find_clip(name)
    return load_clip(ROOT .. voice .. "/" .. name .. ".wav")
        or load_clip(ROOT .. DEFAULT_VOICE .. "/" .. name .. ".wav")
end

local function check_livery()
    local path = ""
    if XPLMFindDataRef("sim/aircraft/view/acf_livery_path") ~= nil then
        path = tostring(get("sim/aircraft/view/acf_livery_path") or "")
    end
    local name = string.lower(string.match(path, "([^/\\]+)[/\\]*$") or "")
    if name ~= livery then
        livery = name
        voice = set.voice ~= "auto" and set.voice or DEFAULT_VOICE
        local words = " " .. string.gsub(name, "[^%w]+", " ") .. " "
        for airline, v in pairs(VOICE_BY_LIVERY) do
            if set.voice == "auto" and string.find(words, " " .. airline .. " ", 1, true) then voice = v end
        end
        logMsg("Q4XP callouts: livery '" .. name .. "', voice '" .. voice .. "'")
        for clip in pairs(TEXT) do find_clip(clip) end
    end
end

local function in_cockpit()
    if read("sim/graphics/view/view_is_external", 0, 0) > 0 then return true end
    local eye, head = read("sim/aircraft/view/acf_peZ", 0), read("sim/graphics/view/pilots_head_z", 0)
    return not eye or not head or math.abs(head - eye) < 3
end

local pm_queue, pa_queue, pm_free, pa_free = {}, {}, 0, 0

local function play(name)              -- returns the length in seconds
    local clip, cockpit = nil, false
    if string.sub(name, 1, 3) == "pa_" then
        -- muffled in the cockpit, also with the door open: this aircraft loads with an open cockpit door
        if in_cockpit() then clip = find_clip(name .. "_cockpit"); cockpit = clip end
        clip = clip or find_clip(name)
    else
        clip = find_clip(name)
    end
    logMsg(string.format("Q4XP callouts: %s (%s)", name, clip and voice .. (cockpit and ", cockpit" or "") or "no clip"))
    if clip then
        play_sound_on_interior_bus(clip.id)
        return clip.seconds
    end
    if set.speak_missing and TEXT[name] then
        XPLMSpeakString(TEXT[name])
        return 0.5 + 0.07 * #TEXT[name]
    end
    return 0
end

-- normal PM call: waits for the previous one, dropped if it is too late to be useful
local function wanted(name) return not OPTION_OF[name] or set[OPTION_OF[name]] end
local pm_ready = false                 -- no PM calls at the gate or while taxiing, see update()
local function say(name)
    if not wanted(name) or not (pm_ready or name == "boarding_complete") then return end
    pm_queue[#pm_queue + 1] = { name = name, expires = clock + 8 }
end
-- time-critical PM call: right now, whatever else is playing
local function say_now(name) pm_queue = {}; pm_free = clock + play(name) end
local function announce(name)
    if set.cabin and wanted(name) then pa_queue[#pa_queue + 1] = { name = name, expires = clock + 90 } end
end

local function run_queues(sterile)
    while pm_queue[1] and pm_queue[1].expires < clock do table.remove(pm_queue, 1) end
    if pm_queue[1] and clock >= pm_free then
        pm_free = clock + 0.15 + play(table.remove(pm_queue, 1).name)
    end
    if sterile then pa_queue = {} end
    while pa_queue[1] and pa_queue[1].expires < clock do table.remove(pa_queue, 1) end
    if pa_queue[1] and clock >= pa_free and clock >= pm_free and not pm_queue[1] then
        pa_free = clock + 2 + play(table.remove(pa_queue, 1).name)
    end
end

---------------------------------------------------------------------------- helpers
local done, since, again = {}, {}, {}

local function once(key)               -- true the first time only
    if done[key] then return false end
    done[key] = true
    return true
end

local function held(key, condition, seconds)   -- true once a condition has lasted long enough
    if not condition then since[key] = nil return false end
    since[key] = since[key] or clock
    return clock - since[key] >= seconds
end

local fd_on = nil                      -- flight director off = visual approach, no deviation calls
local function deviation(name, condition, seconds)    -- repeats at most every DEVIATION_REPEAT_S
    if held(name, condition and fd_on, seconds) and clock >= (again[name] or 0) then
        again[name] = clock + DEVIATION_REPEAT_S
        say(name)
    end
end

local stable = {}
local function settled(key, value, seconds)    -- returns old value once a new one has settled
    local s = stable[key]
    if not s then stable[key] = { now = value, base = value, at = clock } return nil end
    if value ~= s.now then s.now, s.at = value, clock end
    if s.now ~= s.base and clock - s.at >= seconds then
        local old = s.base
        s.base = s.now
        return old
    end
    return nil
end

local function transition_alt()
    if set.transition_alt > 0 then return set.transition_alt end
    local lat = read("sim/flightmodel/position/latitude", 0, 0)
    local lon = read("sim/flightmodel/position/longitude", 0, 0)
    return (lat > 15 and lon < -50) and 18000 or 5000
end

---------------------------------------------------------------------------- flight state
-- phases: gate (before departure) - roll - air - landed - arrived
local phase, p = nil, nil
local air_since, peak, last_mode_change, gate_since, field = 0, 0, -10, 0, 0
local trq_ref, trq_at = 0, 0
local payload_ref, payload_at, payload_low = 0, 0, nil
local alt_pending, alt_changed_at, alt_warned, alt_warned_at, alt_target = false, -10, 0, 0, nil

local function new_flight()
    done, since, again = {}, {}, {}
    phase, gate_since, peak, payload_low = "gate", clock, 0, nil
    alt_pending, alt_warned, alt_target = false, 0, nil
end

---------------------------------------------------------------------------- V1 and VR
-- The aircraft sets its speed bugs itself but does not publish them. These numbers reproduce the
-- bugs in all 17 readings taken in the aircraft (19.5 to 29.1 t, sea level to 5,400 ft, 1 to 49 C):
-- V1 = at 25 t + per tonne * (tonnes - 25) + per 1,000 ft of density altitude; VR = V1, but not below a minimum
local SPEEDS = {
    [5]  = { at25 = 120.28, tonne = 2.947, alt = 0.400, vr_min = 108 },
    [10] = { at25 = 112.01, tonne = 2.704, alt = 0.286, vr_min = 104 },
    [15] = { at25 = 108.45, tonne = 2.338, alt = 0.195, vr_min = 100 },
}
local calc, manual = nil, nil              -- { v1, vr, flaps, weight }

local function calculate_speeds(v)
    calc = nil
    local flaps = math.abs(v.lever * 20 - math.floor(v.lever * 20 + 0.5)) < 0.05 and math.floor(v.lever * 20 + 0.5) or -1
    local s = SPEEDS[flaps == 0 and 5 or flaps]           -- the aircraft uses flaps 5 when they are still up
    if not s or v.weight < 15 or v.weight > 35 then return end
    local density_alt = v.press_alt + 118.8 * (v.oat - (15 - 1.98 * v.press_alt / 1000))
    local v1 = math.floor(s.at25 + s.tonne * (v.weight - 25) + s.alt * density_alt / 1000 + 0.5)
    calc = { v1 = v1, vr = math.max(v1, s.vr_min), flaps = flaps, weight = v.weight }
end

local function speed_calls(v)
    local s = manual or calc
    if not s or not v.ground and done.v1 and done.rotate then return end
    if v.ias >= s.v1 - set.v1_lead and once("v1") then
        if s.vr - s.v1 <= 1 then done.rotate = true; say_now("to_v1_rotate") else say_now("to_v1") end
    end
    if v.ias >= s.vr and once("rotate") then say_now("to_rotate") end
end

local function takeoff_calls(v)
    -- power is set when the levers are in the detent and the torque has stopped rising
    if math.abs(v.torque - trq_ref) > 700 then trq_ref, trq_at = v.torque, clock end
    if v.ground and v.power > 0.70 and v.torque > 12000 and clock - trq_at >= 0.8 and v.ias < 78 and once("power") then
        say(v.autofeather and "to_power_set_af" or "to_power_set")
    end
    if phase == "roll" and v.ias >= 80 and once("80") then say_now("to_80") end
    if phase == "roll" and v.ground then speed_calls(v) end
end

---------------------------------------------------------------------------- altitude select
-- The autopilot only levels off when ALT SEL is armed. It disarms at each capture, and has to be
-- armed again for the next altitude. A second press on ALT SEL also disarms it.
local function altitude_select_calls(v)
    local captured = v.pitch == 4 or v.pitch == 7 or v.pitch == 8
    if v.alt_sel ~= p.alt_sel then alt_pending, alt_changed_at, alt_warned, done.to_go = true, clock, 0, nil end
    if v.alt_arm and not p.alt_arm then
        alt_pending = true
        alt_changed_at = math.max(alt_changed_at, clock - ALT_SET_S + 0.5)
    end
    -- go-around: a few seconds for the crew, then the missed approach altitude has to be armed
    if v.pitch == 6 and p.pitch ~= 6 and not v.alt_arm and phase == "air" then alt_pending, alt_changed_at, alt_warned = true, clock, 0 end
    -- on the glide slope, or level with the approach armed: setting the missed approach altitude is no risk
    local quiet = not v.fd or captured or (v.pitch == 5 and v.pitch_arm == 2) or not (phase == "air" or v.lineup)
    if v.alt_arm then
        since.alt_lost, alt_warned = nil, 0
        if alt_pending and clock - alt_changed_at >= ALT_SET_S then
            alt_pending = false
            say("alt_set_armed")
        end
        return
    end
    if p.alt_arm then
        -- capture disarms it too, and the mode may follow a moment later
        since.alt_lost = clock
    end
    if captured or v.pitch == 5 and not alt_pending then since.alt_lost = nil end
    if since.alt_lost and clock - since.alt_lost >= 0.7 then
        since.alt_lost, alt_pending, alt_changed_at, alt_warned = nil, true, clock - NOT_ARMED_S, 0
    end
    if quiet or not alt_pending or since.alt_lost then return end
    local wait = alt_warned == 0 and clock - alt_changed_at >= NOT_ARMED_S
        or alt_warned == 1 and clock - alt_warned_at >= NOT_ARMED_AGAIN_S
    if wait and math.abs(v.alt - v.alt_sel) > 150 then
        alt_warned, alt_warned_at = alt_warned + 1, clock
        say("alt_not_armed")
    end
end

---------------------------------------------------------------------------- modes and power
local function mode_calls(v)
    -- ahead of everything else: the aircraft itself gives no sound
    if p.ap and not v.ap and phase == "air" then
        pm_queue = { { name = "ap_disengaged", expires = clock + 8 } }
        pm_free = clock + (set.ap_tone and play("ap_tone") or 0)
    elseif v.ap and not p.ap then say("ap_engaged") end

    if v.pitch ~= p.pitch or v.roll ~= p.roll then last_mode_change = clock end
    local was = settled("pitch", v.pitch, 0.6)
    if was and phase == "air" then
        if v.pitch == 2 then say("sel_ias")
        elseif v.pitch == 3 then say("sel_vs")
        elseif v.pitch == 4 then say("alt_captured")
        elseif v.pitch == 5 and was ~= 4 then say("alt_hold")
        elseif v.pitch == 6 and clock - air_since > 60 then say("go_around_mode")
        elseif (v.pitch == 7 or v.pitch == 8) and was ~= 7 then done.gs_alive = true; say("gs_captured") end
    end
    was = settled("roll", v.roll, 0.6)
    if was and phase == "air" then
        if v.roll == 4 then say("sel_hdg")
        elseif v.roll == 17 then say("nav_captured")
        elseif (v.roll == 8 or v.roll == 9) and was ~= 8 then
            done.loc, done.loc_alive = true, true               -- "alive" would come too late now
            say(v.ils and "loc_captured" or "vorloc_captured")
        end
        if v.roll ~= 8 and v.roll ~= 9 then done.loc = nil end
    end
    -- APPR arms both, NAV only the localizer or VOR
    if v.pitch_arm ~= 2 then done.app_armed = nil end
    if held("app_armed", v.pitch_arm == 2, 0.6) and once("app_armed") then done.nav_armed = true; say("arm_app") end
    if v.roll_arm ~= 2 then done.nav_armed = nil end
    if held("nav_armed", v.roll_arm == 2 and v.pitch_arm ~= 2, 1) and once("nav_armed") and phase == "air" then say("arm_nav") end

    -- pressing IAS takes over the present speed: only announce the pilot's own changes
    local own = clock - last_mode_change > 3
    if settled("spd_sel", math.floor(v.spd_sel + 0.5), 2) and own and phase == "air" and v.pitch == 2 then say("spd_set") end
    if settled("hdg_sel", v.hdg_sel, 2.5) and own and phase == "air" and v.roll == 4 then say("hdg_set") end
end

local function power_calls(v)
    -- wide bands, because the axis of a joystick is never exactly in the detent
    local band = v.props > 0.90 and "max" or v.props > 0.62 and v.props < 0.86 and "900" or v.props > 0.40 and v.props <= 0.62 and "850" or nil
    if not band then return end
    local was = settled("props", band, 1)
    if not was or phase ~= "air" then return end
    if band == "max" then
        done.clb_power = nil
        if clock - air_since > 60 then say("max_power_set") end
    elseif v.pitch == 4 or v.pitch == 5 or v.vs < 300 then
        if band == "850" and v.vs > -500 and was ~= "850" then say("cruise_power_set") end
    elseif once("clb_power") then say("clb_power_set") end
end

local FLAPS = { { 0.25, "flaps_5" }, { 0.50, "flaps_10" }, { 0.75, "flaps_15" }, { 1.00, "flaps_35" } }

local function configuration_calls(v)
    if v.lever > 0.2 then done.flaps_out, done.flaps_zero = true, nil end
    if done.flaps_out and held("flaps_zero", v.lever < 0.02 and v.flap < 0.01, 0.3) and once("flaps_zero") then
        done.flaps_out = nil
        say("flaps_zero")
    end
    if v.lever > p.lever + 0.01 then since.flaps_down = clock end       -- on the way in, only "flaps zero"
    if v.lever < p.lever - 0.01 then since.flaps_down = nil end
    for _, f in ipairs(FLAPS) do
        local at = math.abs(v.lever - f[1]) < 0.03 and math.abs(v.flap - f[1]) < 0.03
        if not at then done[f[2]] = nil end
        if held(f[2], at, 0.5) and since.flaps_down and once(f[2]) then say(f[2]) end
    end
    if v.gear then done.gear_up = nil else done.gear_down = nil end
    if held("gear_up", not v.gear and not v.gear_lights, 0.5) and once("gear_up") then say("gear_up_lights_out") end
    if held("gear_down", v.gear and v.gear_ok, 0.5) and once("gear_down") then say("gear_down") end
end

local function altitude_calls(v)
    if v.alt - field >= set.accel_alt and clock - air_since < 300 and v.vs > 0 and once("accel") then say("accel_altitude") end
    local ta = transition_alt()
    if v.vs > 200 and v.alt >= ta - 300 and p.alt < ta - 300 and once("ta") then say("transition_altitude") end
    local off_std = math.abs(v.baro - 29.92)
    if off_std > 0.06 then done.std = nil end            -- small corrections do not count
    if off_std < 0.006 and v.alt > ta - 1500 and v.vs > -200 and math.abs(p.baro - 29.92) >= 0.006 and once("std") then say("baro_std_set") end
    if v.vs < -200 and v.alt <= ta + 300 and p.alt > ta + 300 and once("tl") and off_std < 0.06 then
        say("transition_level")                          -- not called if QNH is already set
    end
    if v.alt >= 10000 and p.alt < 10000 and v.vs > 0 and once("10k_up") then say("ten_thousand_climb") end
    if v.alt <= 10000 and p.alt > 10000 and v.vs < 0 and once("10k_down") then
        say("ten_thousand_descent")
        if once("pa_prepare") then announce("pa_prepare_landing") end
    end

    -- 1,000 to go, only while moving towards the selected altitude
    local gap, old = math.abs(v.alt - v.alt_sel), math.abs(p.alt - p.alt_sel)
    local towards = (v.alt_sel - v.alt) * v.vs > 0 and math.abs(v.vs) > 200
    if gap > 1300 then done.to_go = nil end
    if gap <= 1000 and old > 1000 and v.alt_sel == p.alt_sel and clock - alt_changed_at > (v.alt_arm and 5 or 0) and towards and v.fd
        and v.pitch ~= 4 and v.pitch ~= 7 and v.pitch ~= 8 and v.ra > 500 and once("to_go") then
        if v.alt_arm then say("to_go_armed") else since.to_go = clock end
    end
    -- a capture disarms ALT SEL a moment before the mode changes: look again before warning
    if since.to_go and clock - since.to_go >= 0.7 then
        since.to_go = nil
        if not v.alt_arm and v.pitch ~= 4 and v.pitch ~= 5 and v.pitch ~= 7 and v.pitch ~= 8 then
            alt_warned, alt_warned_at = math.max(alt_warned, 1), clock
            say_now("to_go_not_armed")
        end
    end

    -- altitude hold: the target is the captured altitude, or the present one when ALT was pressed
    if v.pitch == 4 and p.pitch ~= 4 then alt_target = v.alt_sel end
    if v.pitch == 5 and p.pitch ~= 5 and p.pitch ~= 4 then alt_target = v.alt end
    if v.pitch ~= 4 and v.pitch ~= 5 then alt_target = nil end
    if v.baro ~= p.baro then since.baro = clock end
    if since.baro and clock - since.baro > 2 then              -- another altimeter setting: same level, other number
        since.baro = nil
        if alt_target and v.pitch == 5 then alt_target = v.alt end
    end
    deviation("dev_altitude", v.pitch == 5 and alt_target and not since.baro and math.abs(v.alt - alt_target) > 100, 5)
end

local function minimum_calls(v)
    local value = minima.known and minimum(minima.mode) or 0
    local height, before = v.alt, p.alt
    if minima.mode == "DH" then height, before = v.ra, p.ra end
    if height > value + 400 then done.above_min, done.minimums = nil, nil end
    -- in the approach configuration only; a value changed during the approach does not trigger a call
    if value <= 0 or v.vs > -100 or clock - air_since < 90 or not (v.gear or v.lever > 0.2) then return end
    if before > value + 100 and height <= value + 100 and height > value and once("above_min") then say_now("one_hundred_above") end
    if before > value and height <= value and once("minimums") then say_now("minimums") end
end

local function approach_calls(v)
    -- start again after a go-around, or when climbing away from an approach
    if (v.pitch == 6 and p.pitch ~= 6) or (v.ra >= 3000 and p.ra < 3000 and v.vs > 300) then
        for _, k in ipairs({ "loc_alive", "gs_alive", "stable" }) do done[k] = nil end
        since.loc_wide, since.gs_wide, since.loc_alive, since.gs_alive = nil, nil, nil, nil
    end
    local h, g = math.abs(v.hdef), math.abs(v.vdef)
    local away = clock - air_since > 90 and v.ra > 500 and (v.gear or v.lever > 0.2 or v.roll_arm == 2 or v.roll == 8 or v.roll == 9) or done.loc_alive
    if v.ils and v.loc_ok and away then
        if h >= 2.2 then since.loc_wide = clock end
        if since.loc_wide and held("loc_alive", h > 0 and h < 2.0, 1.5) and once("loc_alive") then say("loc_alive") end
        if v.gs_ok and g >= 2.2 then since.gs_wide = clock end
        if since.gs_wide and done.loc_alive and v.gs_ok and held("gs_alive", g > 0 and g < 2.0, 1.5) and once("gs_alive") then say("gs_alive") end
    end

    local final = v.gear and v.lever > 0.2 and v.vs < -200 and clock - air_since > 90
    if v.ra > 1200 then done.stable = nil end
    if final and v.ra <= 1000 and v.ra > 850 and once("stable") then
        local ok = v.gear_ok and v.lever > 0.7 and math.abs(v.flap - v.lever) < 0.03 and v.vs > -1300
        if v.ils and done.loc then ok = ok and h < 1 and (not v.gs_ok or g < 1) end
        say(ok and "stable_1000" or "unstable_1000")
    end
    deviation("dev_localizer", final and v.ra < 1000 and v.ra > 100 and v.ils and done.loc and v.loc_ok and h > 0.5, 1.5)
end

local function cabin_calls(v)
    -- the crew reacts a little later than the switch; back within that time = no announcement
    local belts_changed = settled("belts", v.belts > 0 and 1 or 0, BELTS_DELAY_S)
    if phase == "gate" then
        if v.cabin_open then done.was_open = true end
        if v.cabin_open or not v.beacon then done.demo_ok = true end       -- not again right after a flight
        -- boarding: the payload has gone up and then stopped changing. Fuel alone does not count.
        -- Loading tools add passengers in steps: wait a minute, or until the cabin doors close.
        if math.abs(v.payload - payload_ref) > 1 then payload_ref, payload_at = v.payload, clock end
        payload_low = math.min(payload_low or v.payload, v.payload)
        local quiet = clock - payload_at > 60
        if v.payload - payload_low > 500
            and (quiet or done.was_open and not v.cabin_open) and once("boarded") then
            say("boarding_complete")
            if once("pa_welcome") then announce("pa_welcome") end
        end
        -- no loading used: welcome when the doors are closed and the beacon is on
        if done.was_open and not v.cabin_open and (done.boarded or v.beacon) and once("pa_welcome") then announce("pa_welcome") end
        if done.was_open and not v.cabin_open and (done.boarded or v.beacon) and once("pa_arm") then announce("pa_arm_doors") end
        if done.demo_ok and not v.any_open and (v.beacon or v.gs > 3) and once("pa_demo") then announce("pa_safety_demo") end
        if done.pa_demo and v.lineup and once("pa_seats_to") then announce("pa_seats_takeoff") end
    elseif phase == "air" then
        local t = clock - air_since
        if t > 120 and v.lever > 0.2 then done.flaps_app = true end
        if t > AFTER_TAKEOFF_S and v.belts > 0 and v.vs > 0 and not done.pa_descent and once("pa_after_to") then announce("pa_after_takeoff") end
        if v.belts <= 0 and p.belts > 0 then done.pa_after_to = true end
        if belts_changed and v.belts <= 0 then announce("pa_belts_off") end
        local descending = v.vs < -500 and v.alt < peak - 1500
        if belts_changed and v.belts > 0 then
            if v.vs < -300 or v.alt < peak - 1500 then
                if once("pa_descent") then announce("pa_descent") end
            else announce("pa_turbulence") end
        elseif descending and peak > 10000 and once("pa_descent") then announce("pa_descent") end
        -- not right after "belts off", and not in the descent or approach
        local belts_off = held("belts_off", v.belts <= 0, 40)
        if belts_off and (v.alt > CAPTAIN_ALT_FT or t > CAPTAIN_AFTER_S) and v.vs > -300 and v.alt > peak - 1500
            and not done.pa_descent and not done.flaps_app and once("pa_cruise") then announce("pa_captain_cruise") end
        if peak < 10000 and done.flaps_app and once("pa_prepare") then announce("pa_prepare_landing") end
        if v.gear and not p.gear and once("pa_seats_ldg") then done.pa_prepare = true; announce("pa_seats_landing") end
        -- T.O./GA pressed again during the initial climb is not a go-around
        if v.gear and not p.gear then done.was_approach = true end
        if v.pitch == 6 and p.pitch ~= 6 and done.was_approach then since.go_around = clock end
        if since.go_around and clock - since.go_around > 120 then since.go_around = nil; announce("pa_go_around") end
    elseif phase == "arrived" then
        if v.gs < 25 and once("pa_landed") then announce("pa_after_landing") end
        local parked = held("parked", v.gs < 1 and v.engines_off and v.park_brake, 3)
        if parked and once("pa_disarm") then announce("pa_disarm_doors") end
        if done.pa_disarm and (v.cabin_open or v.belts <= 0) and once("pa_bye") then announce("pa_goodbye") end
    end
end

---------------------------------------------------------------------------- pushback
-- Sends the tug once per flight. BetterPushback connects it and then opens the planner.
local PUSHBACK_COMMAND = "BetterPushback/connect_first"

local function pushback(v)
    if not set.pushback or phase ~= "gate" or done.pushback then return end
    local ready = v.ground and v.gs < 0.5 and v.engines_off and v.beacon and not v.any_open
    if held("tug", ready and v.apu, 5) then
        done.pushback = true
        if read("bp/started", 0, 0) > 0 then return end               -- already called by the pilot
        if XPLMFindCommand(PUSHBACK_COMMAND) == nil then
            logMsg("Q4XP callouts: BetterPushback not found")
            return
        end
        logMsg("Q4XP callouts: calling BetterPushback")
        command_once(PUSHBACK_COMMAND)
    elseif held("no_apu", ready and not v.apu, 20) and once("no_apu") then
        logMsg("Q4XP callouts: pushback is waiting for the APU")
    end
end

---------------------------------------------------------------------------- main loop
local function update(v)
    if phase == nil then                      -- script (re)loaded, possibly in the air
        new_flight()
        trq_ref, trq_at = v.torque, clock
        if not v.ground then
            phase, air_since, peak, field = "air", clock - 400, v.alt, v.alt - v.ra
            done.positive, done.pa_after_to, done.accel, done.clb_power = true, true, true, true
            done.gear_down, done.gear_up = v.gear, not v.gear
            done.loc = v.roll == 8 or v.roll == 9
        end
        p = v
    end

    if v.fd ~= fd_on then
        fd_on = v.fd
        logMsg("Q4XP callouts: flight director " .. (fd_on and "on" or "off, no deviation calls"))
    end
    -- PM calls start when lining up: engines running, FLIGHT/TAXI switch in FLIGHT, and strobe or
    -- landing lights on, or at takeoff power. They stop after the landing roll.
    if phase == "gate" then pm_ready = v.lineup or v.engines and v.power > 0.6
    else pm_ready = phase ~= "arrived" end

    if phase == "gate" or phase == "roll" then
        if v.ground then field = v.alt end
        if phase == "gate" and v.ground and v.ias >= 40 and v.gs >= 30 and v.power > 0.5 then phase = "roll" end
        if phase == "roll" and v.ground and v.gs < 30 then       -- rejected takeoff
            phase = "gate"
            done.power, done["80"], done.v1, done.rotate = nil, nil, nil, nil
        end
        takeoff_calls(v)
        if held("airborne", not v.ground, 0.5) then
            phase, air_since, peak = "air", clock, v.alt
            done.gear_down = true                                -- the takeoff configuration is not news
            since.flaps_down = nil
        end
    elseif phase == "air" then
        peak = math.max(peak, v.alt)
        if v.vs > 300 and v.ra > 35 and v.ra < 1000 and clock - air_since < 30 and once("positive") then say("positive_rate") end
        configuration_calls(v)
        altitude_calls(v)
        approach_calls(v)
        minimum_calls(v)
        if held("touchdown", v.ground, 0.3) then phase, since.landed, manual = "landed", clock, nil end
    elseif phase == "landed" then
        local t = clock - since.landed
        if held("spoilers", v.spoiler > 50, 0.15) and not done.spoiler then done.spoiler = true; say("spoilers_deployed") end
        if t > 4 and v.ias > 60 and once("spoiler") then say("no_spoilers") end
        if v.ias <= 60 and p.ias > 60 and once("l60") then say("ldg_60") end
        if v.ias < 40 or v.gs < 30 then phase = "arrived" end
        if held("airborne", not v.ground, 2) then              -- touch and go
            new_flight()
            phase, air_since, peak, done.positive, done.gear_down = "air", clock, v.alt, true, true
        end
    elseif phase == "arrived" then
        if (done.pa_bye and clock >= pa_free and not v.any_open and not pa_queue[1]) or (v.ias > 60 and v.power > 0.6) then new_flight() end
    end

    if phase == "gate" or phase == "arrived" then calculate_speeds(v) end      -- fixed once rolling
    altitude_select_calls(v)
    mode_calls(v)
    power_calls(v)
    cabin_calls(v)
    pushback(v)
    run_queues(phase == "roll")
    p = v
end

local last_time, next_run, next_livery = nil, 0, 0
local started_at = nil

function q4xp_callouts_frame()
    local now = read("sim/time/total_running_time_sec", 0, 0)
    local step = math.max(0, math.min(now - (last_time or now), 0.5))
    last_time = now
    track_minima()
    if read("sim/time/paused", 0, 0) > 0 or read("sim/time/is_in_replay", 0, 0) > 0 then return end
    clock = clock + step
    started_at = started_at or clock
    if clock - started_at < 8 or clock < next_run then return end      -- let the aircraft load first
    next_run = clock + 0.05
    if XPLMFindDataRef(Q .. "FMA/pitch_act") == nil then                  -- not ready, or another aircraft
        next_run = clock + 10
        return
    end
    if clock >= next_livery then next_livery = clock + 5; check_livery() end
    update(read_all())
end

---------------------------------------------------------------------------- settings window
local wnd, voices = nil, {}

local function find_voices()           -- voice folders that exist, from the lists at the top
    local seen = {}
    voices = { "auto" }
    local function add(name)
        if name == "auto" or seen[name] then return end
        seen[name] = true
        local f = io.open(ROOT .. name .. "/to_80.wav", "rb")
        if f then f:close(); voices[#voices + 1] = name end
    end
    add(DEFAULT_VOICE)
    add(set.voice)
    for _, name in pairs(VOICE_BY_LIVERY) do add(name) end
    table.sort(voices, function(a, b) return a ~= b and (a == "auto" or (b ~= "auto" and a < b)) end)
end

local function voice_label(name) return name == "auto" and "Automatic (by livery)" or name end

local function checkbox(option)
    local changed, value = imgui.Checkbox(option[3], set[option[1]])
    if changed then
        set[option[1]] = value
        save_settings()
        if option[1] == "cabin" and not value then pa_queue = {} end
    end
end

local function group(name)
    for _, o in ipairs(OPTIONS) do if o[5] == name then checkbox(o) end end
end

local function stepper(key, text, step, low, high)
    local value = set[key]
    if imgui.Button(" - ##" .. key) then value = math.max(low, value - step) end
    imgui.SameLine()
    if imgui.Button(" + ##" .. key) then value = math.min(high, value + step) end
    imgui.SameLine()
    imgui.TextUnformatted(text)
    if value ~= set[key] then set[key] = value; save_settings() end
end

local function minimums_window()
    imgui.TextUnformatted(minima.known and "Minimums, counted from the knob. Correct them here if the display shows another value:"
        or "Minimums unknown (scripts reloaded). Please set the values from the display:")
    for _, m in ipairs({ "DH", "MDA" }) do
        local step = 0
        if imgui.Button(" -100 ##" .. m) then step = -100 end
        imgui.SameLine()
        if imgui.Button(" - ##" .. m) then step = -MIN_STEP[m] end
        imgui.SameLine()
        if imgui.Button(" + ##" .. m) then step = MIN_STEP[m] end
        imgui.SameLine()
        if imgui.Button(" +100 ##" .. m) then step = 100 end
        imgui.SameLine()
        imgui.TextUnformatted(m .. " " .. minimum(m) .. " ft" .. (minima.mode == m and "  (selected)" or ""))
        if step ~= 0 then
            minima[m], minima.known = math.max(0, minimum(m) + step), true
            save_minima()
        end
    end
end

local function speeds_window()
    local s = manual or calc
    if not s then imgui.TextUnformatted("Takeoff speeds: set flaps 5, 10 or 15") return end
    imgui.TextUnformatted(manual and "Takeoff speeds, set by hand for this flight:" or string.format(
        "Takeoff speeds for %.1f t and flaps %d. Compare them with the display:", s.weight, s.flaps == 0 and 5 or s.flaps))
    for _, n in ipairs({ "v1", "vr" }) do
        local step = 0
        if imgui.Button(" - ##" .. n) then step = -1 end
        imgui.SameLine()
        if imgui.Button(" + ##" .. n) then step = 1 end
        imgui.SameLine()
        imgui.TextUnformatted(string.upper(n) .. " " .. s[n] .. " kt")
        if step ~= 0 then
            manual = { v1 = s.v1, vr = s.vr }
            manual[n] = manual[n] + step
            if manual.vr < manual.v1 then if n == "v1" then manual.vr = manual.v1 else manual.v1 = manual.vr end end
            s = manual
        end
    end
    if manual and calc and imgui.Button("Back to automatic") then manual = nil end
end

function q4xp_callouts_build()
    speeds_window()
    imgui.Separator()
    minimums_window()
    imgui.Separator()
    imgui.TextUnformatted(ALWAYS_ON)
    imgui.Separator()
    imgui.TextUnformatted("Optional calls")
    group("calls")
    imgui.Separator()
    imgui.TextUnformatted("Cabin")
    group("cabin")
    if set.cabin then group("cabin2") end
    imgui.Separator()
    imgui.TextUnformatted("Voice")
    if imgui.BeginCombo("##voice", voice_label(set.voice)) then
        for _, name in ipairs(voices) do
            if imgui.Selectable(voice_label(name), name == set.voice) and name ~= set.voice then
                set.voice, livery = name, nil
                check_livery()                         -- loads the voice
                save_settings()
            end
        end
        imgui.EndCombo()
    end
    imgui.SameLine()
    if imgui.Button("Test") then play("to_power_set") end
    group("voice")
    imgui.Separator()
    group("other")
    imgui.Separator()
    stepper("v1_lead", "Call V1 " .. set.v1_lead .. " kt early", 1, 0, 10)
    stepper("accel_alt", "Acceleration altitude: " .. set.accel_alt .. " ft above the runway", 100, 400, 3000)
    local ta = set.transition_alt
    stepper("transition_alt", "Transition altitude: " .. (ta > 0 and ta .. " ft" or "automatic"), 1000, 0, 20000)
    imgui.Separator()
    if imgui.Button("Restore defaults") then
        reset_settings()
        livery = nil
        check_livery()
        save_settings()
    end
end

function q4xp_callouts_closed() wnd = nil end

function q4xp_callouts_window()        -- opens or closes the window
    if wnd then
        local old = wnd
        wnd = nil
        float_wnd_destroy(old)
        return
    end
    find_voices()
    wnd = float_wnd_create(600, 940, 1, true)
    float_wnd_set_title(wnd, "Q4XP Crew Callouts")
    float_wnd_set_imgui_builder(wnd, "q4xp_callouts_build")
    float_wnd_set_onclose(wnd, "q4xp_callouts_closed")
end

if SUPPORTS_FLOATING_WINDOWS then
    create_command("FlyWithLua/Q4XP_callouts/settings", "Q4XP Crew Callouts: open or close the settings",
        "q4xp_callouts_window()", "", "")
    -- directly in the Plugins menu; FlyWithLua removes the item when scripts are reloaded.
    -- Older FlyWithLua versions cannot do that: use the FlyWithLua Macros submenu there.
    local item = -1
    if XPLMFindPluginsMenu and XPLMAppendMenuItemWithCommand then
        local menu = XPLMFindPluginsMenu()
        if menu then
            item = XPLMAppendMenuItemWithCommand(menu, "Q4XP Crew Callouts settings", "FlyWithLua/Q4XP_callouts/settings") or -1
        end
    end
    if item < 0 then add_macro("Q4XP Crew Callouts settings", "q4xp_callouts_window()") end
else
    logMsg("Q4XP callouts: no windows in this FlyWithLua version, please edit settings.txt")
end

do_every_frame("q4xp_callouts_frame()")
logMsg("Q4XP callouts 1.1 loaded")
