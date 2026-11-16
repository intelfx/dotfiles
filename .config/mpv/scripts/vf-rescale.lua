-- vf-rescale.lua
--
-- Dynamically update a vf= filter (by default `scale_vaapi`) to downscale the
-- video to the window size. Intended to use with low-power VOs (dmabuf-wayland)
-- to offload downscaling to the GPU.
--
-- This is intended to be used per-profile. Enable conditionally with a script-opt:
--
--   [low-power]
--   ...
--   script-opts-append=vf-rescale-enabled=yes
--
-- Options (script-opts=vf-rescale-*=...):
--   enabled  - yes/no
--   filter   - filter template; %w and %h are replaced with the target size
--   hwdec    - only act if hwdec-current equals this value (empty = always)
--   delay    - debounce interval for window resizes, in seconds
--   label    - vf label used for the filter

local options = {
    enabled = false,
    filter = "scale_vaapi:w=%w:h=%h:mode=hq:out_range=full",
    hwdec = "vaapi",
    delay = 0.5,
    label = "scale-to-window",
}

local applied = nil   -- currently applied "WxH", or nil if no filter is set
local timer = nil

local function remove_filter()
    if applied then
        mp.msg.verbose("removing @" .. options.label)
        mp.commandv("vf", "remove", "@" .. options.label)
        applied = nil
    end
end

local function even(x)
    return math.max(2, math.floor(x / 2) * 2)
end

local function update()
    if not options.enabled then
        remove_filter()
        return
    end

    if options.hwdec ~= "" and mp.get_property("hwdec-current") ~= options.hwdec then
        remove_filter()
        return
    end

    -- Decoder output, i.e. the input of the filter chain. We must not use
    -- video-params or osd-dimensions margins here, because those are
    -- computed from the output of our own filter.
    local dec = mp.get_property_native("video-dec-params")
    local osd = mp.get_property_native("osd-dimensions")
    if not dec or not dec.w or not dec.dw or not osd or not osd.w or osd.w == 0 then
        return
    end

    -- Window size in physical pixels. The rotation is applied by the VO
    -- after the filter chain, so fit against the unrotated window.
    local win_w, win_h = osd.w, osd.h
    if (dec.rotate or 0) % 180 == 90 then
        win_w, win_h = win_h, win_w
    end

    -- Scale factor that fits the (aspect-corrected) video into the window.
    -- It is applied uniformly to the storage size, so that the sample aspect
    -- ratio passed through by the filter keeps the display aspect correct.
    local s = math.min(win_w / dec.dw, win_h / dec.dh)
    if s >= 1 then
        -- The video is not larger than the window; nothing to downscale.
        remove_filter()
        return
    end

    local w, h = even(dec.w * s), even(dec.h * s)
    local key = w .. "x" .. h
    if key == applied then
        return
    end

    local f = options.filter:gsub("%%w", tostring(w)):gsub("%%h", tostring(h))
    mp.msg.verbose(("window %dx%d, video %dx%d -> %s"):format(osd.w, osd.h, dec.w, dec.h, f))
    -- "vf add" with an existing label replaces that filter in place.
    -- If the new chain fails to initialize, mpv restores the old one.
    if mp.commandv("vf", "add", "@" .. options.label .. ":" .. f) then
        applied = key
    else
        mp.msg.warn("failed to apply " .. f)
    end
end

local function schedule()
    if timer then
        timer:kill()
        timer:resume()
    else
        timer = mp.add_timeout(options.delay, update)
    end
end

require("mp.options").read_options(options, "vf-rescale", function()
    if timer then
        timer:kill()
        timer = nil
    end
    update()
end)

mp.observe_property("osd-dimensions", "native", schedule)
mp.observe_property("video-dec-params", "native", schedule)
mp.observe_property("hwdec-current", "string", schedule)
