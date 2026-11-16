-- ytdl-resize.lua
--
-- Dynamically set ytdl-format= to limit the stream formats to the resolution
-- of the mpv output display. If not known, global value is left in place.
--
-- Template (script-opts=ytdl-resize-format=...):
--   %w -> display-width
--   %h -> display-height

local options = {
    format = "bestvideo*[vcodec!*=?av01][width<=?%w][height<=?%h][fps<=?60]+bestaudio/best",
}
require("mp.options").read_options(options, "ytdl-resize")

-- ytdl-hook uses priority 10, lower = earlier
mp.add_hook("on_load", 9, function()
    local w = mp.get_property_number("display-width")
    local h = mp.get_property_number("display-height")
    if not w or not h then
        mp.msg.verbose("display resolution unknown, not updating ytdl-format")
        return
    end

    local fmt = options.format:gsub("%%w", tostring(w)):gsub("%%h", tostring(h))
    mp.msg.verbose(("display %dx%d -> ytdl-format=%s"):format(w, h, fmt))
    mp.set_property("file-local-options/ytdl-format", fmt)
end)
