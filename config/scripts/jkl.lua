-- jkl.lua - JKL shuttle + frame stepping for mpv - v1.10

local speeds = {1, 2, 4, 8}
local dir = 0   -- 1 = forward, -1 = backward, 0 = stopped
local idx = 0

-- Codecs where every frame stands alone. These play backward best from mpv's seekable cache;
-- anything else gets stuck in it when the end of the file is in the cache, so there it is off.
local INTRA = {}
for c in ("prores prores_raw dnxhd hap cfhd mjpeg jpeg2000 ffv1 rawvideo v210 v410 r210 r10k qtrle png dvvideo"):gmatch("%S+") do
    INTRA[c] = true
end

-- Hardware decoders run out of frame slots when playing backward and skip whole
-- sections: decode on the CPU meanwhile.
local hwdec = nil
local function set_dir(want)
    if mp.get_property("play-direction") == want then return end
    if want == "backward" then
        hwdec = hwdec or mp.get_property("hwdec")
        mp.set_property("hwdec", "no")
        mp.set_property("play-direction", want)
    else
        mp.set_property("play-direction", want)
        if hwdec then mp.set_property("hwdec", hwdec) end
        hwdec = nil
    end
end
local function set_forward_dir() set_dir("forward") end

local function stop()
    dir, idx = 0, 0
    mp.set_property_bool("pause", true)
    mp.set_property_number("speed", 1)
    set_forward_dir()
end

local function shuttle(d)
    if dir == d then
        idx = math.min(idx + 1, #speeds)
    else
        dir, idx = d, 1
    end
    set_dir(d > 0 and "forward" or "backward")
    mp.set_property_number("speed", speeds[idx])
    mp.set_property_bool("pause", false)
end

local function toggle()
    if mp.get_property_bool("pause") then
        dir = 0
        shuttle(1)
    else
        stop()
    end
end

-- Audio-only files (or audio with cover art) have no frames to step:
-- step by one timecode frame instead. Keep in sync with AUDIO_TC_FPS in review-ui.lua.
local AUDIO_TC_FPS = 25

local function audio_only()
    local v = mp.get_property_native("current-tracks/video")
    return v == nil or v.albumart == true
end

local function step(cmd)
    dir, idx = 0, 0
    mp.set_property_bool("pause", true)
    mp.set_property_number("speed", 1)
    set_forward_dir()
    if audio_only() then
        local d = (cmd == "frame-step") and 1 or -1
        mp.commandv("no-osd", "seek", d / AUDIO_TC_FPS, "relative+exact")
    else
        mp.command(cmd)
    end
end

-- Keep state in sync if playback is paused some other way (mouse, end of file)
mp.observe_property("pause", "bool", function(_, paused)
    if paused then dir, idx = 0, 0 end
end)

mp.register_event("file-loaded", function()
    dir, idx = 0, 0
    mp.set_property_number("speed", 1)
    set_forward_dir()
    local v = mp.get_property_native("current-tracks/video")
    mp.set_property_bool("demuxer-seekable-cache", v ~= nil and INTRA[v.codec] == true)
end)

-- Looping backward: at the start of the clip mpv jumps to the very end, finds no frame there
-- and stays stuck. Send it to the last frame instead, and it plays on from there.
mp.observe_property("time-pos", "number", function(_, pos)
    if not pos or dir ~= -1 or mp.get_property("loop-file") == "no" then return end
    local dur = mp.get_property_number("duration")
    if not dur or pos < dur - 0.001 then return end
    local f = not audio_only() and mp.get_property_number("container-fps") or AUDIO_TC_FPS
    mp.commandv("no-osd", "seek", math.max(0, dur - 1 / f), "absolute+exact")
end)

-- Scrubbing (review-ui.lua): pause while the playhead is held, then carry on
-- exactly as before - same speed, direction and shuttle step - if it was playing.
local held = nil
mp.register_script_message("scrub-begin", function()
    if held then return end
    held = {paused = mp.get_property_bool("pause"), dir = dir, idx = idx}
    mp.set_property_bool("pause", true)
end)
mp.register_script_message("scrub-end", function()
    if not held then return end
    local h = held
    held = nil
    if not h.paused then
        dir, idx = h.dir, h.idx
        mp.set_property_bool("pause", false)
    end
end)

mp.add_key_binding(nil, "forward", function() shuttle(1) end)
mp.add_key_binding(nil, "reverse", function() shuttle(-1) end)
mp.add_key_binding(nil, "stop", stop)
mp.add_key_binding(nil, "toggle", toggle)
mp.add_key_binding(nil, "step-forward", function() step("frame-step") end, {repeatable = true})
mp.add_key_binding(nil, "step-back", function() step("frame-back-step") end, {repeatable = true})
