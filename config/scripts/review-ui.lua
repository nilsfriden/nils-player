-- review-ui.lua - fixed info bar + transport bar for mpv - v1.10
--
-- The picture is never covered: the script reserves a strip above and below the
-- video (video-margin-ratio-*) and draws only inside those strips.
--
--   Top bar    : SRC timecode + frame (left)   resolution, fps, codec, audio (right)
--   Bottom bar : scrub bar, transport buttons, shuttle state, duration
--   M          : full MediaInfo report in a side panel (picture shrinks, not covered)
--
-- Source timecode and codec name come from the bundled mi-helper.exe (MediaInfo).
-- Drop-frame timecode is shown with ';' and counted as non-drop.

local ov = mp.create_osd_overlay("ass-events")

-- ---------------------------------------------------------------- style
-- Family colors (Nils Apps design system), written blue-green-red
local C = {
    bar    = "&H1C1A1A&",   -- bg
    panel  = "&H131111&",   -- bg-well
    sep    = "&H302C2C&",   -- line
    hover  = "&H3D3838&",   -- control-hover
    track  = "&H433E3E&",   -- track: scrub track, pressed button, shuttle button that is on
    played = "&HA8A3A3&",   -- text-muted
    text   = "&HEAEDED&",   -- text
    dim    = "&HA8A3A3&",   -- text-muted
    accent = "&H41A5F2&",   -- accent: playhead, and labels that say you are not seeing the original
    warn   = "&H6AC4F0&",   -- warn
    err    = "&H969AF1&",   -- error
}
-- One typeface, Inter, bundled in portable_config/fonts under the family name "Inter Tabular",
-- so an Inter installed on the PC cannot take its place. libass knows each weight as a family
-- of its own. A font size in ASS is the line height, 1.21 times the size of the letters.
local LINE = 1.21
local T = {
    body     = {font = "Inter Tabular", size = 13},            -- sentences: notices, "Drop a clip on the window"
    small    = {font = "Inter Tabular", size = 12},            -- facts about the file, frame count, duration, hints, MediaInfo
    label    = {font = "Inter Tabular Medium", size = 12},     -- tokens (SRC, Proxy, Paused) and section labels
    timecode = {font = "Inter Tabular Medium", size = 16},     -- the timecode readout
    wordmark = {font = "Inter Tabular SemiBold", size = 13},   -- the app's name in the empty player
}
for _, st in pairs(T) do st.px = st.size end          -- size on screen; layout() scales it
-- Text widths are calculated, so the top bar knows what fits. These are the widths of the
-- characters 32 to 126 in the bundled files, in thousandths of the letter size. All digits
-- have one width, so a running timecode stays where it is.
local ADV = {
    ["Inter Tabular"] = {
        281, 278, 403, 631, 638, 812, 639, 222, 362, 362, 500, 659, 280, 460, 276, 357, 648, 648, 648,
        648, 648, 648, 648, 648, 648, 648, 276, 280, 659, 659, 659, 507, 936, 676, 651, 727, 719, 598,
        587, 743, 740, 264, 543, 652, 562, 889, 753, 761, 635, 761, 639, 638, 642, 741, 676, 949, 642,
        665, 625, 362, 357, 362, 469, 452, 497, 564, 621, 558, 621, 582, 361, 609, 591, 237, 237, 544,
        237, 869, 585, 597, 609, 609, 372, 523, 364, 581, 557, 812, 540, 557, 541, 362, 327, 362, 659,
    },
    ["Inter Tabular Medium"] = {
        265, 294, 400, 637, 643, 828, 651, 217, 378, 378, 522, 666, 288, 463, 283, 368, 659, 659, 659,
        659, 659, 659, 659, 659, 659, 659, 283, 288, 666, 666, 666, 526, 968, 700, 654, 735, 722, 603,
        586, 749, 742, 270, 552, 664, 564, 898, 747, 768, 639, 768, 645, 643, 651, 738, 700, 978, 666,
        685, 639, 378, 368, 378, 475, 460, 497, 569, 626, 568, 626, 587, 369, 617, 602, 249, 249, 556,
        249, 884, 597, 602, 617, 617, 384, 536, 372, 594, 566, 825, 551, 566, 551, 378, 342, 378, 666,
    },
    ["Inter Tabular SemiBold"] = {
        248, 309, 396, 643, 649, 844, 663, 213, 393, 393, 543, 673, 295, 466, 290, 379, 670, 670, 670,
        670, 670, 670, 670, 670, 670, 670, 290, 295, 673, 673, 673, 544, 999, 724, 657, 744, 724, 608,
        586, 755, 744, 275, 561, 677, 566, 906, 741, 775, 643, 776, 651, 649, 660, 734, 724, 1007, 690,
        705, 653, 393, 379, 393, 481, 468, 497, 575, 630, 577, 630, 593, 377, 625, 613, 261, 261, 569,
        261, 898, 610, 608, 625, 625, 397, 549, 380, 608, 576, 837, 562, 576, 562, 393, 358, 393, 673,
    },
}
-- The characters 160 to 255 (accented letters, the multiplication sign, the middle dot) in
-- Inter; the heavier weights are within a few percent of it.
local ADV_LATIN1 = {
    281, 278, 558, 631, 723, 548, 266, 551, 591, 915, 449, 540, 540, 460, 670, 449,
    455, 659, 420, 430, 497, 622, 599, 276, 267, 313, 449, 540, 884, 926, 949, 507,
    676, 676, 676, 676, 676, 676, 990, 727, 598, 598, 598, 598, 264, 264, 264, 264,
    719, 753, 761, 761, 761, 761, 761, 659, 761, 741, 741, 741, 741, 665, 631, 609,
    564, 564, 564, 564, 564, 564, 925, 558, 582, 582, 582, 582, 237, 237, 237, 237,
    580, 585, 597, 597, 597, 597, 597, 659, 597, 581, 581, 581, 581, 557, 609, 557,
}
local ELLIPSIS = "\226\128\166"
local VERSION = "v1.10"

-- ---------------------------------------------------------------- state
local W, H, S = 0, 0, 1
local L = {}                  -- layout, rebuilt on resize
local clip = {}               -- per-file info
local panel = {open = false, lines = {}, top = 1, page = 1}
local mouse = {x = -1, y = -1}
local drag = false
local pressed = nil           -- transport button being held down
local tc_elapsed = false      -- true: show elapsed time from 00:00:00:00 instead of the file's timecode

-- timecode base and label for the current display mode
local function tc_base()
    if tc_elapsed then return 0 end
    return clip.base or 0
end
local function tc_label()
    if tc_elapsed then return "REL" end
    return clip.label or "REL"
end
-- the elapsed mode is only "overriding" something when the file has its own timecode
local function tc_overridden() return tc_elapsed and clip.label == "SRC" end
local ui_bindings = false
local margins = {t = -1, b = -1, r = -1}

-- ---------------------------------------------------------------- helpers
-- Inter draws an x between two digits as a multiplication sign. Names and values must show
-- the characters they are made of ("0x1F", "clip_1920x1080.mov"), so such an x gets a run of
-- its own, by a change in alpha nobody can see, and the font leaves it alone.
local function esc(s)
    s = mp.command_native({"escape-ass", tostring(s)})
    return (s:gsub("(%d)x%f[%d]", "%1{\\1a&H01&}x{\\1a&H00&}"))
end

local CHAR = "[%z\1-\127\194-\244][\128-\191]*"
-- Width in pixels of one character, and of a text, in one of the styles
local function char_w(ch, st)
    local b, n = ch:byte(1), nil
    if b < 128 then
        n = ADV[st.font][b - 31]
    elseif b == 194 or b == 195 then
        n = ADV_LATIN1[(b - 194) * 64 + ch:byte(2) - 159]
    elseif ch == ELLIPSIS then
        n = 821
    end
    -- Anything else is not in the tables, or comes from another font: allow for a wide
    -- letter, and for a full square from the CJK blocks on.
    return (n or (b < 227 and 760 or 1000)) * st.px / 1000
end
local function width(s, st)
    local w = 0
    for ch in s:gmatch(CHAR) do w = w + char_w(ch, st) end
    return w
end

-- Cut a text to a width, ending in an ellipsis
local function shorten(s, st, w)
    if width(s, st) <= w then return s end
    local room, out = w - width(ELLIPSIS, st), {}
    for ch in s:gmatch(CHAR) do
        room = room - char_w(ch, st)
        if room < 0 then break end
        out[#out + 1] = ch
    end
    return #out > 0 and table.concat(out) .. ELLIPSIS or ""
end

local function r(n) return math.floor(n + 0.5) end

local function rect(x0, y0, x1, y1, col)
    return string.format("{\\an7\\pos(0,0)\\bord0\\shad0\\1c%s\\p1}m %d %d l %d %d l %d %d l %d %d{\\p0}",
        col, x0, y0, x1, y0, x1, y1, x0, y1)
end

local function shape(path, col)
    return string.format("{\\an7\\pos(0,0)\\bord0\\shad0\\1c%s\\p1}%s{\\p0}", col, path)
end

-- A text in one of the styles. ass, if given, is drawn in place of s and is already escaped.
local function text(x, y, an, st, col, s, clip_rect, ass)
    local c = clip_rect and string.format("\\clip(%d,%d,%d,%d)", clip_rect[1], clip_rect[2], clip_rect[3], clip_rect[4]) or ""
    return string.format("{\\q2\\an%d\\pos(%d,%d)\\fn%s\\fs%.2f\\bord0\\shad0\\1c%s%s}%s",
        an, x, y, st.font, st.px * LINE, col, c, ass or esc(s))
end

local function in_box(b, x, y)
    return b and x >= b[1] and x < b[3] and y >= b[2] and y < b[4]
end

-- ---------------------------------------------------------------- timecode
local function fps()
    local f = mp.get_property_number("container-fps")
    if not f or f <= 0 then f = mp.get_property_number("estimated-vf-fps") end
    return f
end

local function tc_to_frames(tc, rate)
    local h, m, s, f = tc:match("^(%d+)[:;.](%d+)[:;.](%d+)[:;.](%d+)$")
    if not h then return nil end
    return ((tonumber(h) * 60 + tonumber(m)) * 60 + tonumber(s)) * rate + tonumber(f)
end

local function frames_to_tc(n, rate, drop)
    n = math.max(0, n)
    local f = n % rate
    local ts = math.floor(n / rate)
    return string.format("%02d:%02d:%02d%s%02d",
        math.floor(ts / 3600) % 24, math.floor(ts / 60) % 60, ts % 60, drop and ";" or ":", f)
end

local function fmt_fps(f)
    if not f then return "? fps" end
    local s = string.format("%.3f", f):gsub("0+$", ""):gsub("%.$", "")
    return s .. " fps"
end

-- ---------------------------------------------------------------- clip info
local function helper_path()
    return mp.command_native({"expand-path", "~~exe_dir/mi-helper.exe"})
end

local function run(args)
    local res = mp.command_native({
        name = "subprocess", args = args,
        capture_stdout = true, capture_stderr = true, playback_only = false,
    })
    if res and res.status == 0 and res.stdout then return res.stdout end
    return nil
end

-- ---------------------------------------------------------------- Canon RAW -> proxy
-- .CRM can't be decoded by mpv/FFmpeg. When one is opened, play the matching proxy from
-- the "Proxy" subfolder next to it (Blackmagic Proxy Generator layout): same clip name,
-- optionally with a suffix, any of the extensions below.
local utils = require "mp.utils"
local proxy = {}              -- per load: raw = CRM path, file = proxy path, missing = clip name
local notice = nil            -- shown in the top bar when nothing could be played
local opened = ""             -- the file being loaded, for that message
local PROXY_EXT = {mov = true, mp4 = true, mxf = true, m4v = true}

local function ext_of(p) return (p:match("%.([^.\\/]+)$") or ""):lower() end
local function stem(f) return (f:gsub("%.[^.]+$", "")):lower() end
local function is_crm(p) return ext_of(p) == "crm" end
local function trim_sep(d) return (d:gsub("[\\/]+$", "")) end
local function is_url(p) return p:match("^%a[%w+.-]*://") ~= nil end

local function find_proxy(crm)
    local dir, file = utils.split_path(crm)
    local base = stem(file)
    local pdir = utils.join_path(dir, "Proxy")
    local exact, prefix
    for _, f in ipairs(utils.readdir(pdir, "files") or {}) do
        if PROXY_EXT[ext_of(f)] then
            local b = stem(f)
            if b == base then exact = f
            elseif not prefix and b:sub(1, #base) == base then prefix = f end
        end
    end
    local hit = exact or prefix
    return hit and utils.join_path(pdir, hit) or nil
end

-- A proxy opened directly: find its RAW in the parent of the Proxy folder
local function find_raw(p)
    local dir, file = utils.split_path(p)
    local parent, last = utils.split_path(trim_sep(dir))
    if last:lower() ~= "proxy" then return nil end
    local base = stem(file)
    for _, f in ipairs(utils.readdir(parent, "files") or {}) do
        if is_crm(f) then
            local b = stem(f)
            if base == b or base:sub(1, #b) == b then return utils.join_path(parent, f) end
        end
    end
    return nil
end

mp.add_hook("on_load", 50, function()
    proxy = {}
    local p = mp.get_property("stream-open-filename") or ""
    opened = p
    if is_url(p) then return end
    if is_crm(p) then
        proxy.raw = p
        local hit = find_proxy(p)
        if hit then
            proxy.file = hit
            mp.set_property("stream-open-filename", hit)
        else
            -- don't let mpv open the RAW (it would play the audio only)
            local _, f = utils.split_path(p)
            proxy.missing = f
            mp.set_property("stream-open-filename", "null://")
        end
    else
        local raw = find_raw(p)
        if raw then proxy.raw, proxy.file = raw, p end
    end
end)

-- Dropping a folder: remove proxies whose RAW is also in the playlist (they'd play twice)
local function dedupe_playlist()
    local pl = mp.get_property_native("playlist") or {}
    local raws = {}
    for _, e in ipairs(pl) do
        if is_crm(e.filename) then
            local d, f = utils.split_path(e.filename)
            raws[#raws + 1] = {dir = trim_sep(d):lower(), base = stem(f)}
        end
    end
    if #raws == 0 then return end
    for i = #pl, 1, -1 do
        local e = pl[i]
        if not e.current and not is_crm(e.filename) then
            local d, f = utils.split_path(e.filename)
            local parent, last = utils.split_path(trim_sep(d))
            if last:lower() == "proxy" then
                parent = trim_sep(parent):lower()
                local b = stem(f)
                for _, rw in ipairs(raws) do
                    if rw.dir == parent and (b == rw.base or b:sub(1, #rw.base) == rw.base) then
                        mp.commandv("playlist-remove", i - 1)
                        break
                    end
                end
            end
        end
    end
end
mp.observe_property("playlist-count", "number", function() mp.add_timeout(0, dedupe_playlist) end)

local function audio_summary()
    local tracks = mp.get_property_native("track-list") or {}
    local n, ch = 0, 0
    for _, t in ipairs(tracks) do
        if t.type == "audio" then
            n = n + 1
            ch = ch + (t["demux-channel-count"] or 0)
        end
    end
    if n == 0 then return "no audio" end
    if n == 1 then return ch .. " ch" end
    return string.format("%d ch in %d tracks", ch, n)
end

-- Audio-only files have no frame rate: timecode is shown at this rate.
-- Keep in sync with AUDIO_TC_FPS in jkl.lua.
local AUDIO_TC_FPS = 25

local function is_audio_only()
    local v = mp.get_property_native("current-tracks/video")
    return v == nil or v.albumart == true
end

local function audio_details()
    local ap = mp.get_property_native("audio-params") or {}
    local codec = mp.get_property("audio-codec-name") or ""
    local parts = {}
    if ap.samplerate then
        local k = ap.samplerate / 1000
        parts[#parts + 1] = (k == math.floor(k) and string.format("%d", k) or string.format("%.1f", k)) .. " kHz"
    end
    local bits = codec:match("^pcm_[su](%d+)") or codec:match("^pcm_f(%d+)")
    if bits then
        parts[#parts + 1] = bits .. "-bit PCM"
    elseif codec ~= "" then
        parts[#parts + 1] = codec:upper()
    end
    parts[#parts + 1] = audio_summary()
    return parts
end

local function load_clip_info()
    clip = {loaded = true, fps = fps(), base = 0, label = "REL", drop = false, codec = nil}
    if is_audio_only() then
        clip.audio_only = true
        clip.fps = AUDIO_TC_FPS
        -- Broadcast WAV: start timecode is stored as samples since midnight
        local tref = tonumber(mp.get_property("metadata/by-key/time_reference") or "")
        local sr = tonumber(mp.get_property("audio-params/samplerate") or "")
            or tonumber((mp.get_property_native("current-tracks/audio") or {})["demux-samplerate"] or "")
        if tref and sr and sr > 0 then
            clip.base = r(tref / sr * AUDIO_TC_FPS)
            clip.label = "SRC"
        end
    end
    local path = proxy.file or mp.get_property("path") or ""
    local is_local = not is_url(path)

    local function info(p)
        local t = {}
        local out = run({helper_path(), "info", p})
        if out then
            for k, v in out:gmatch("([%w_]+)=([^\r\n]*)") do t[k] = v end
        end
        return t
    end

    local kv = is_local and info(path) or {}

    -- RAW original behind a proxy: its resolution and timecode
    if proxy.raw then
        local rk = info(proxy.raw)
        clip.proxy = true
        clip.raw_w, clip.raw_h = tonumber(rk.width), tonumber(rk.height)
        clip.raw_tc = (rk.tc and rk.tc ~= "") and rk.tc or nil
    end

    -- source timecode: mpv metadata, then MediaInfo, then ffprobe on PATH
    local tc = mp.get_property("metadata/by-key/timecode")
    if (not tc or tc == "") and kv.tc and kv.tc ~= "" then tc = kv.tc end
    if (not tc or tc == "") and is_local and not next(kv) then
        local out = run({"ffprobe", "-v", "error",
            "-show_entries", "format_tags=timecode:stream_tags=timecode",
            "-of", "default=noprint_wrappers=1:nokey=1", path})
        tc = out and out:match("(%d+[:;.]%d+[:;.]%d+[:;.]%d+)")
    end
    if tc and tc ~= "" and clip.fps and clip.label ~= "SRC" then
        local n = tc_to_frames(tc:match("(%d+[:;.]%d+[:;.]%d+[:;.]%d+)") or "", r(clip.fps))
        if n then
            clip.base, clip.label, clip.drop = n, "SRC", tc:find(";") ~= nil
        end
    end

    -- codec name
    local fmt, prof, com = kv.format or "", kv.profile or "", kv.commercial or ""
    if com ~= "" and com ~= fmt then
        clip.codec = com
    elseif fmt == "ProRes" and prof ~= "" then
        clip.codec = "ProRes " .. prof
    elseif fmt ~= "" then
        clip.codec = ({AVC = "H.264", HEVC = "H.265"})[fmt] or fmt
    else
        local vf = mp.get_property("video-format") or "?"
        clip.codec = vf:upper()
    end
    if kv.bitdepth and kv.bitdepth ~= "" and not clip.codec:find("ProRes") then
        clip.codec = clip.codec .. " " .. kv.bitdepth .. "-bit"
    end

    -- proxy timecode should match the RAW; flag it if not
    if clip.proxy and clip.raw_tc and clip.fps then
        local rn = tc_to_frames(clip.raw_tc:match("(%d+[:;.]%d+[:;.]%d+[:;.]%d+)") or "", r(clip.fps))
        if rn and (clip.label ~= "SRC" or rn ~= clip.base) then
            clip.tc_mismatch = true
            -- the RAW's timecode is the reference
            clip.base, clip.label = rn, "SRC"
        end
    end
end

-- ---------------------------------------------------------------- layout
local function layout()
    local d = mp.get_property_native("osd-dimensions") or {}
    W, H = d.w or 0, d.h or 0
    S = mp.get_property_number("display-hidpi-scale") or 1
    if S <= 0 then S = 1 end
    if W <= 0 or H <= 0 then return end

    L.top_h = r(30 * S)
    L.bot_h = r(74 * S)
    L.pad = r(12 * S)
    L.gap = r(16 * S)
    for _, st in pairs(T) do st.px = st.size * S end
    L.top = {0, 0, W, L.top_h}
    -- clickable timecode area (label + timecode) in the top bar, sized when it is drawn
    L.tcbox = L.tcbox or {0, 0, 0, 0}
    L.bot = {0, H - L.bot_h, W, H}

    -- scrub bar (click area) and its drawn track
    local sy0 = H - L.bot_h + r(6 * S)
    L.scrub = {L.pad, sy0, W - L.pad, sy0 + r(24 * S)}
    L.track_y = {sy0 + r(9 * S), sy0 + r(15 * S)}

    -- buttons
    local bw, bh = r(42 * S), r(30 * S)
    local by1 = H - r(8 * S)
    local by0 = by1 - bh
    local names = {"start", "back", "rev", "play", "fwd", "step", "end"}
    local x = r(W / 2 - bw * #names / 2)
    L.buttons = {}
    for i, n in ipairs(names) do
        L.buttons[i] = {name = n, box = {x, by0, x + bw, by1}}
        x = x + bw
    end
    -- loop and fullscreen at the right, when there is room beside the transport buttons
    L.right = W - L.pad
    if x + L.gap + 2 * bw <= L.right then
        L.buttons[#names + 1] = {name = "loop", box = {L.right - 2 * bw, by0, L.right - bw, by1}}
        L.buttons[#names + 2] = {name = "full", box = {L.right - bw, by0, L.right, by1}}
        L.right = L.right - 2 * bw - L.pad
    end
    L.transport_x1 = x
    L.row2_cy = r((by0 + by1) / 2)

    -- MediaInfo side panel
    L.panel_w = math.min(r(600 * S), math.floor(W * 0.5))
    L.panel = {W - L.panel_w, L.top_h, W, H - L.bot_h}
    L.plh = r(18 * S)
    panel.page = math.max(1, math.floor((L.panel[4] - L.panel[2] - 2 * L.pad - L.plh) / L.plh))
end

local function apply_margins()
    if W <= 0 or H <= 0 then return end
    local t, b = L.top_h / H, L.bot_h / H
    local rr = panel.open and (L.panel_w / W) or 0
    if math.abs(t - margins.t) > 1e-4 then mp.set_property_number("video-margin-ratio-top", t); margins.t = t end
    if math.abs(b - margins.b) > 1e-4 then mp.set_property_number("video-margin-ratio-bottom", b); margins.b = b end
    if math.abs(rr - margins.r) > 1e-4 then mp.set_property_number("video-margin-ratio-right", rr); margins.r = rr end
end

-- ---------------------------------------------------------------- icons
local function icon(name, cx, cy, col)
    local u = S
    local h = r(7 * u)  -- half height
    local function tl(x0, x1) return string.format("m %d %d l %d %d l %d %d ", r(x1), cy - h, r(x0), cy, r(x1), cy + h) end
    local function tr(x0, x1) return string.format("m %d %d l %d %d l %d %d ", r(x0), cy - h, r(x1), cy, r(x0), cy + h) end
    local function bar(x0, x1) return string.format("m %d %d l %d %d l %d %d l %d %d ", r(x0), cy - h, r(x1), cy - h, r(x1), cy + h, r(x0), cy + h) end
    -- closed outline from x, y pairs around the center; sx, sy = -1 mirrors it
    local function poly(pts, sx, sy)
        local t = {}
        for i = 1, #pts, 2 do
            t[#t + 1] = string.format("%s%d %d", i == 1 and "m " or "l ", r(cx + sx * pts[i] * u), r(cy + sy * pts[i + 1] * u))
        end
        return table.concat(t, " ") .. " "
    end
    local function corners(pts) return poly(pts, 1, 1) .. poly(pts, -1, 1) .. poly(pts, 1, -1) .. poly(pts, -1, -1) end
    local p
    if name == "start" then p = bar(cx - 8*u, cx - 6*u) .. tl(cx - 6*u, cx + 7*u)
    elseif name == "back" then p = tl(cx - 7*u, cx + 3*u) .. bar(cx + 4*u, cx + 6*u)
    elseif name == "rev" then p = tl(cx - 10*u, cx) .. tl(cx, cx + 10*u)
    elseif name == "play" then p = tr(cx - 6*u, cx + 8*u)
    elseif name == "pause" then p = bar(cx - 6*u, cx - 2*u) .. bar(cx + 2*u, cx + 6*u)
    elseif name == "fwd" then p = tr(cx - 10*u, cx) .. tr(cx, cx + 10*u)
    elseif name == "step" then p = bar(cx - 6*u, cx - 4*u) .. tr(cx - 3*u, cx + 7*u)
    elseif name == "end" then p = tr(cx - 7*u, cx + 6*u) .. bar(cx + 6*u, cx + 8*u)
    elseif name == "loop" then
        local half = {-8, -1, -8, -5, 3, -5, 3, -8, 8, -4, 3, 0, 3, -3, -6, -3, -6, -1}
        p = poly(half, 1, 1) .. poly(half, -1, -1)
    elseif name == "full" then p = corners({7, 7, 2, 7, 2, 5, 5, 5, 5, 2, 7, 2})
    elseif name == "unfull" then p = corners({2, 2, 7, 2, 7, 4, 4, 4, 4, 7, 2, 7})
    end
    return shape(p, col)
end

local HINTS = {
    start = "Go to the start (Home)", back = "Back one frame (Left)", rev = "Play backward (J)",
    play = "Play (Space)", fwd = "Play forward (L)", step = "Forward one frame (Right)",
    ["end"] = "Go to the end (End)", loop = "Loop this clip (R)", full = "Fullscreen (F)",
}

-- Break the report into rows that fit the panel: {name, value} or {header = ...}
local function panel_rows()
    if panel.rows and panel.rows_w == L.panel_w then return panel.rows end
    local rows = {}
    local inner = L.panel_w - 2 * L.pad
    local name_w = math.min(r(inner * 0.42), r(216 * S))
    local function cut(s, w)
        local out, line, used = {}, {}, 0
        for ch in s:gmatch(CHAR) do
            local cw = char_w(ch, T.small)
            if used + cw > w and #line > 0 then
                -- after a space or a slash in the second half of the line, otherwise mid-word
                local n = #line
                local at = n
                for i = n, math.ceil(n / 2), -1 do
                    if line[i]:find("[ /\\]") then at = i break end
                end
                out[#out + 1] = table.concat(line, "", 1, at)
                local rest = {}
                for i = at + 1, n do rest[#rest + 1] = line[i] end
                line, used = rest, width(table.concat(rest), T.small)
            end
            line[#line + 1] = ch
            used = used + cw
        end
        out[#out + 1] = table.concat(line)
        return out
    end
    for _, l in ipairs(panel.lines) do
        local name, val = l:match("^(.-)%s*:%s(.*)$")
        if name and name ~= "" then
            local a, b = cut(name, name_w - r(8 * S)), cut(val, inner - name_w)
            for i = 1, math.max(#a, #b) do rows[#rows + 1] = {a[i] or "", b[i] or ""} end
        else
            rows[#rows + 1] = {header = l}
        end
    end
    panel.rows, panel.rows_w, panel.name_w = rows, L.panel_w, name_w
    return rows
end

-- ---------------------------------------------------------------- render
local function render()
    layout()
    if W <= 0 or H <= 0 then return end
    apply_margins()

    local ev = {}
    local function add(s) ev[#ev + 1] = s end

    local pos = mp.get_property_number("time-pos")
    local dur = mp.get_property_number("duration")
    local paused = mp.get_property_bool("pause")
    local speed = mp.get_property_number("speed") or 1
    local backward = mp.get_property("play-direction") == "backward"
    local loaded = clip.loaded and pos ~= nil
    local f = clip.fps
    local rate = f and r(f) or 25

    -- ---------- top bar
    add(rect(0, 0, W, L.top_h, C.bar))
    add(rect(0, L.top_h - 1, W, L.top_h, C.sep))
    local cy = r(L.top_h / 2)
    local hint                  -- what the thing under the mouse does, shown in the bottom bar
    if loaded and f then
        local frame = r(pos * f)
        local last = dur and (r(dur * f) - 1) or nil
        local tc = frames_to_tc(tc_base() + frame, rate, clip.drop) .. (clip.drop and " DF" or "")

        -- Each item: text, color, when to drop it in a narrow window (0 = never, 1 = first), style.
        -- The items on the left stand apart; the facts on the right are joined with middle dots.
        local left, right = {}, {}
        -- SRC and REL take the same room, so the timecode stays put when T switches between them
        left[#left + 1] = {tc_label(), tc_overridden() and C.accent or C.dim, 0, T.label,
            w = math.max(width("SRC", T.label), width("REL", T.label))}
        left[#left + 1] = {tc, C.text, 0, T.timecode}
        if clip.audio_only then
            left[#left + 1] = {string.format("TC @ %d fps", AUDIO_TC_FPS), C.dim, 2, T.small}
            right[#right + 1] = {"Audio", C.dim, 1, T.label}
            for i, s in ipairs(audio_details()) do right[#right + 1] = {s, C.text, 5 - math.min(i, 3), T.small} end
        else
            -- as wide as the last frame number, so the items after it stay still: the digits
            -- the number is short of are drawn as zeros nobody can see
            local n, rest = tostring(frame), last and (" / " .. last) or ""
            local ghost = ("0"):rep(math.max(0, (last and #tostring(last) or 1) - #n))
            left[#left + 1] = {"F " .. ghost .. n .. rest, C.dim, 4, T.small,
                ass = "F {\\alpha&HFF&}" .. ghost .. "{\\alpha&H00&}" .. n .. rest}
            if clip.proxy then
                left[#left + 1] = {"Proxy", C.accent, 0, T.label}
                if clip.tc_mismatch then left[#left + 1] = {"TC differs from RAW", C.warn, 8, T.label} end
                -- RAW resolution in full brightness, then the proxy's own details dimmed
                right[#right + 1] = {(clip.raw_w and clip.raw_h)
                    and string.format("RAW %d \195\151 %d", clip.raw_w, clip.raw_h) or "RAW", C.text, 7, T.small}
            end
            local col = clip.proxy and C.dim or C.text
            local w, h = mp.get_property_number("width"), mp.get_property_number("height")
            if w and h then
                right[#right + 1] = {string.format("%s%d \195\151 %d", clip.proxy and "proxy " or "", w, h),
                    col, clip.proxy and 3 or 6, T.small}
            end
            right[#right + 1] = {fmt_fps(f), col, 5, T.small}
            if (clip.codec or "") ~= "" then right[#right + 1] = {clip.codec, col, 2, T.small} end
            right[#right + 1] = {audio_summary(), col, 1, T.small}
        end
        local function item_w(it) return it.w or width(it[1], it[4]) end
        local space, dot = width(" ", T.small), width("\194\183", T.small)

        -- drop the least important items until the rest fits
        local function total()
            local w = 2 * L.pad
            for _, it in ipairs(left) do w = w + item_w(it) + L.gap end
            for i, it in ipairs(right) do w = w + item_w(it) + (i > 1 and 2 * space + dot or 0) end
            return w + (#right > 0 and L.gap or 0)
        end
        while total() > W do
            local side, at, lowest
            for _, s in ipairs({left, right}) do
                for i, it in ipairs(s) do
                    if it[3] > 0 and (not lowest or it[3] < lowest) then side, at, lowest = s, i, it[3] end
                end
            end
            if not side then break end
            table.remove(side, at)
        end

        L.tcbox = {0, 0, r(L.pad + item_w(left[1]) + L.gap + item_w(left[2]) + L.gap / 2), L.top_h}
        if in_box(L.tcbox, mouse.x, mouse.y) then
            if clip.label == "SRC" then
                add(rect(L.tcbox[1], L.tcbox[2], L.tcbox[3], L.tcbox[4] - 1, C.hover))
                hint = tc_elapsed and "Show the file's timecode (T)" or "Show time from the start (T)"
            else
                hint = "This file has no timecode of its own"
            end
        end
        local x = L.pad
        for _, it in ipairs(left) do
            add(text(r(x), cy, 4, it[4], it[2], it[1], nil, it.ass))
            x = x + item_w(it) + L.gap
        end
        x = W - L.pad
        for i = #right, 1, -1 do
            local it = right[i]
            add(text(r(x), cy, 6, it[4], it[2], it[1]))
            x = x - item_w(it) - space
            if i > 1 then
                add(text(r(x), cy, 6, T.small, C.dim, "\194\183"))
                x = x - dot - space
            end
        end
    else
        L.tcbox = {0, 0, 0, 0}
        local idle = mp.get_property_bool("idle-active")
        if notice then
            add(text(L.pad, cy, 4, T.body, C.err, shorten(notice, T.body, W - 2 * L.pad)))
        elseif not idle then
            add(text(L.pad, cy, 4, T.body, C.dim, "Loading" .. ELLIPSIS))
        else
            -- empty player: the app's own header
            local d = r(4 * S)
            local k = r(d * 0.5523)
            local x = L.pad + d
            add(shape(string.format("m %d %d b %d %d %d %d %d %d b %d %d %d %d %d %d b %d %d %d %d %d %d b %d %d %d %d %d %d",
                x - d, cy, x - d, cy - k, x - k, cy - d, x, cy - d, x + k, cy - d, x + d, cy - k, x + d, cy,
                x + d, cy + k, x + k, cy + d, x, cy + d, x - k, cy + d, x - d, cy + k, x - d, cy), C.accent))
            x = x + d + r(12 * S)
            add(text(x, cy, 4, T.wordmark, C.text, "Nils-Player"))
            add(text(r(x + width("Nils-Player", T.wordmark) + 12 * S), cy, 4, T.small, C.dim, VERSION))
            local s = "Drop a clip on the window"
            if W > r(240 * S) + width(s, T.body) then add(text(W - L.pad, cy, 6, T.body, C.dim, s)) end
        end
    end

    -- ---------- bottom bar
    add(rect(0, H - L.bot_h, W, H, C.bar))
    add(rect(0, H - L.bot_h, W, H - L.bot_h + 1, C.sep))

    local x0, x1 = L.scrub[1], L.scrub[3]
    local ty0, ty1 = L.track_y[1], L.track_y[2]
    add(rect(x0, ty0, x1, ty1, C.track))
    if loaded and dur and dur > 0 then
        local px = x0 + r((x1 - x0) * math.min(1, math.max(0, pos / dur)))
        add(rect(x0, ty0, px, ty1, C.played))
        local px0 = px - math.floor(S)
        add(rect(px0, L.scrub[2] + r(4 * S), px0 + r(2 * S), L.scrub[4] - r(4 * S), C.accent))
        -- hover position on the scrub bar: marker on the bar, timecode in the row below
        if not drag and in_box(L.scrub, mouse.x, mouse.y) and f then
            local hf = r(math.min(1, math.max(0, (mouse.x - x0) / (x1 - x0))) * dur * f)
            add(rect(mouse.x, ty0 - r(3 * S), mouse.x + 1, ty1 + r(3 * S), C.text))
            hint = "Go to " .. frames_to_tc(tc_base() + hf, rate, clip.drop)
        end
    end

    -- buttons
    local looping = mp.get_property("loop-file", "no") ~= "no"
    local full = mp.get_property_bool("fullscreen")
    for _, b in ipairs(L.buttons) do
        local bx = b.box
        local active = (b.name == "rev" and not paused and backward)
                    or (b.name == "fwd" and not paused and not backward and speed > 1)
                    or (b.name == "loop" and looping)
        local enabled = loaded or b.name == "loop" or b.name == "full"
        local over = enabled and in_box(bx, mouse.x, mouse.y)
        if active or (over and pressed == b.name) then
            add(rect(bx[1], bx[2], bx[3], bx[4], C.track))
        elseif over then
            add(rect(bx[1], bx[2], bx[3], bx[4], C.hover))
        end
        local name = b.name
        if over then hint = HINTS[name] end
        if name == "play" and loaded and not paused then
            name = "pause"
            if over then hint = "Pause (K)" end
        elseif name == "full" and full then
            name = "unfull"
            if over then hint = "Leave fullscreen (F)" end
        elseif name == "loop" and looping and over then
            hint = "Stop looping (R)"
        end
        add(icon(name, r((bx[1] + bx[3]) / 2), L.row2_cy, enabled and C.text or C.track))
    end

    -- shuttle state and hint (left), duration (right), as far as there is room beside the buttons
    local room = L.buttons[1].box[1] - L.gap - L.pad
    if loaded or hint then
        local state = (not loaded and "") or paused and "Paused" or string.format("%s %gx", backward and "Rev" or "Play", speed)
        -- the hint starts after the widest state, so it does not move when the state changes
        local state_w = r(math.max(width("Paused", T.label), width("Play 8x", T.label))) + L.gap
        if hint and width(hint, T.small) + state_w <= room then
            add(text(L.pad + state_w, L.row2_cy, 4, T.small, C.dim, hint))
        elseif hint and width(hint, T.small) <= room then
            state = nil         -- too narrow for both: the hint takes its place while the mouse is there
            add(text(L.pad, L.row2_cy, 4, T.small, C.dim, hint))
        end
        if state and width(state, T.label) <= room then
            add(text(L.pad, L.row2_cy, 4, T.label, paused and C.dim or C.text, state))
        end
        if loaded and dur and f then
            local room = L.right - L.transport_x1 - L.gap
            local tc = frames_to_tc(r(dur * f), rate, clip.drop)
            local s = width("DUR " .. tc, T.small) <= room and "DUR " .. tc or tc
            if width(s, T.small) <= room then add(text(L.right, L.row2_cy, 6, T.small, C.dim, s)) end
        end
    end

    -- ---------- MediaInfo panel
    if panel.open then
        local p = L.panel
        add(rect(p[1], p[2], p[3], p[4], C.panel))
        add(rect(p[1], p[2], p[1] + 1, p[4], C.sep))
        local rows = panel_rows()
        panel.top = math.max(1, math.min(panel.top, #rows - panel.page + 1))
        local last = math.min(#rows, panel.top + panel.page - 1)
        local y = p[2] + L.pad
        for i = panel.top, last do
            local row = rows[i]
            local my = y + r(L.plh / 2)
            if row.header and row.header ~= "" then
                -- section label: no capitals and no rule, the empty row above it separates
                add(text(p[1] + L.pad, my, 4, T.label, C.dim, shorten(row.header, T.label, L.panel_w - 2 * L.pad)))
            elseif not row.header then
                add(text(p[1] + L.pad, my, 4, T.small, C.dim, row[1]))
                add(text(p[1] + L.pad + panel.name_w, my, 4, T.small, C.text, row[2]))
            end
            y = y + L.plh
        end
        add(text(p[1] + L.pad, p[4] - L.pad, 1, T.small, C.dim,
            shorten(string.format("%d-%d of %d \194\183 scroll \194\183 M closes", panel.top, last, #rows),
                T.small, L.panel_w - 2 * L.pad)))
    end

    ov.res_x, ov.res_y = W, H
    ov.data = table.concat(ev, "\n")
    ov:update()
end

-- ---------------------------------------------------------------- MediaInfo panel
local function panel_scroll(d)
    local maxtop = math.max(1, #panel_rows() - panel.page + 1)
    panel.top = math.max(1, math.min(panel.top + d, maxtop))
    render()
end

local panel_keys = {
    {"UP", function() panel_scroll(-1) end},
    {"DOWN", function() panel_scroll(1) end},
    {"PGUP", function() panel_scroll(-panel.page) end},
    {"PGDWN", function() panel_scroll(panel.page) end},
    {"HOME", function() panel_scroll(-1e6) end},
    {"END", function() panel_scroll(1e6) end},
}

local function panel_close()
    if not panel.open then return end
    panel.open = false
    for i in ipairs(panel_keys) do mp.remove_key_binding("ui-panel-" .. i) end
    mp.remove_key_binding("ui-panel-esc")
    render()
end

local function panel_open()
    local path = proxy.file or mp.get_property("path")
    if not path then return end
    local out = run({helper_path(), "report", path}) or run({"mediainfo", path})
    if not out then
        out = run({"ffprobe", "-v", "error", "-hide_banner", "-show_format", "-show_streams", path})
    end
    if out and proxy.raw then
        -- proxy first, then the RAW original
        local raw = run({helper_path(), "report", proxy.raw})
        out = "Proxy\n" .. out .. "\n\nRAW original\n" .. (raw or "(MediaInfo could not read the RAW file)")
    end
    out = out or "MediaInfo could not read this file"
    panel.lines, panel.rows = {}, nil
    for l in (out .. "\n"):gmatch("(.-)\r?\n") do panel.lines[#panel.lines + 1] = l end
    while #panel.lines > 0 and panel.lines[#panel.lines] == "" do panel.lines[#panel.lines] = nil end
    panel.top, panel.open = 1, true
    for i, k in ipairs(panel_keys) do
        mp.add_forced_key_binding(k[1], "ui-panel-" .. i, k[2], {repeatable = true})
    end
    mp.add_forced_key_binding("ESC", "ui-panel-esc", panel_close)
    render()
end

local function toggle_tc()
    tc_elapsed = not tc_elapsed
    render()
end
mp.add_key_binding(nil, "tc-mode", toggle_tc)

mp.add_key_binding(nil, "mediainfo", function()
    if panel.open then panel_close() else panel_open() end
end)

-- ---------------------------------------------------------------- mouse
-- Codecs where every frame is a keyframe: exact seeks are cheap, so scrubbing is exact.
-- Others (H.264, H.265 ...) scrub on keyframes and land exactly on release.
local INTRA = {prores = true, hap = true, dnxhd = true, mjpeg = true, cfhd = true,
    dxv = true, png = true, rawvideo = true, v210 = true, v410 = true, r210 = true,
    jpeg2000 = true, ffv1 = true, utvideo = true, huffyuv = true, qtrle = true,
    tiff = true, exr = true, dpx = true}

local function scrub_flags()
    local v = mp.get_property_native("current-tracks/video")
    if not v or v.albumart or INTRA[v.codec or ""] then return "exact" end
    return "keyframes"
end

local scrub_last = nil
local function seek_to_x(x, flags)
    local dur = mp.get_property_number("duration")
    if not dur or dur <= 0 then return end
    local frac = math.min(1, math.max(0, (x - L.scrub[1]) / (L.scrub[3] - L.scrub[1])))
    flags = flags or "exact"
    -- skip repeats of the same spot while the mouse moves less than a pixel
    if flags ~= "exact" or scrub_last ~= frac then
        mp.commandv("no-osd", "seek", frac * 100, "absolute-percent", flags)
    end
    scrub_last = frac
end

local actions = {
    start = function() mp.commandv("no-osd", "seek", 0, "absolute", "exact") end,
    back  = function() mp.command("script-binding jkl/step-back") end,
    rev   = function() mp.command("script-binding jkl/reverse") end,
    play  = function() mp.command("script-binding jkl/toggle") end,
    fwd   = function() mp.command("script-binding jkl/forward") end,
    step  = function() mp.command("script-binding jkl/step-forward") end,
    ["end"] = function() mp.commandv("no-osd", "seek", 100, "absolute-percent", "exact") end,
    loop  = function() mp.commandv("no-osd", "cycle-values", "loop-file", "inf", "no") end,
    full  = function() mp.commandv("no-osd", "cycle", "fullscreen") end,
}
mp.add_key_binding(nil, "loop", actions.loop)

local function on_click(t)
    if t.event == "down" then
        if in_box(L.tcbox, mouse.x, mouse.y) then
            toggle_tc()
            return
        end
        if in_box(L.scrub, mouse.x, mouse.y) then
            -- scrub: pause while held, picture follows the mouse; play state is
            -- restored on release (jkl.lua keeps speed and direction)
            drag = true
            scrub_last = nil
            mp.commandv("script-message-to", "jkl", "scrub-begin")
            seek_to_x(mouse.x, scrub_flags())
            return
        end
        for _, b in ipairs(L.buttons) do
            if in_box(b.box, mouse.x, mouse.y) then
                pressed = b.name
                actions[b.name]()
                render()
                return
            end
        end
    elseif t.event == "up" then
        pressed = nil
        if drag then
            drag = false
            -- land frame-accurately where the mouse was let go, then resume
            scrub_last = nil
            seek_to_x(mouse.x, "exact")
            mp.commandv("script-message-to", "jkl", "scrub-end")
        end
        render()
    end
end

local function on_wheel(d)
    if panel.open and in_box(L.panel, mouse.x, mouse.y) then
        panel_scroll(d * 3)
    elseif in_box(L.bot, mouse.x, mouse.y) or in_box(L.top, mouse.x, mouse.y) then
        mp.command(d > 0 and "script-binding jkl/step-forward" or "script-binding jkl/step-back")
    end
end

local function set_ui_bindings(on)
    if on == ui_bindings then return end
    ui_bindings = on
    if on then
        mp.add_forced_key_binding("MBTN_LEFT", "ui-click", on_click, {complex = true})
        mp.add_forced_key_binding("MBTN_LEFT_DBL", "ui-dbl", function() end)
        mp.add_forced_key_binding("WHEEL_UP", "ui-wup", function() on_wheel(-1) end)
        mp.add_forced_key_binding("WHEEL_DOWN", "ui-wdn", function() on_wheel(1) end)
    else
        for _, n in ipairs({"ui-click", "ui-dbl", "ui-wup", "ui-wdn"}) do mp.remove_key_binding(n) end
    end
end

mp.observe_property("mouse-pos", "native", function(_, m)
    if not m then return end
    mouse.x, mouse.y = m.hover == false and -1 or m.x, m.hover == false and -1 or m.y
    if drag then seek_to_x(m.x, scrub_flags()) end
    local in_ui = in_box(L.top, mouse.x, mouse.y) or in_box(L.bot, mouse.x, mouse.y)
        or (panel.open and in_box(L.panel, mouse.x, mouse.y))
    if not in_ui then pressed = nil end
    set_ui_bindings(in_ui or drag)
    render()
end)

-- ---------------------------------------------------------------- events
mp.register_event("file-loaded", function()
    if panel.open then panel_close() end
    notice = nil
    load_clip_info()
    render()
end)

mp.register_event("end-file", function(e)
    clip = {}
    if proxy.missing then
        notice = "No proxy for " .. proxy.missing .. " \194\183 open it in Cinema RAW Development"
    elseif e and e.reason == "error" then
        local _, f = utils.split_path(opened)
        notice = "Could not play " .. f .. " \194\183 damaged, or not video or audio"
    end
    render()
end)

for _, p in ipairs({"time-pos", "pause", "speed", "play-direction", "duration",
                    "osd-dimensions", "display-hidpi-scale", "width", "height",
                    "container-fps", "track-list", "idle-active", "audio-params",
                    "loop-file", "fullscreen"}) do
    mp.observe_property(p, "native", function(name)
        if name == "container-fps" and clip.loaded then clip.fps = fps() end
        render()
    end)
end
