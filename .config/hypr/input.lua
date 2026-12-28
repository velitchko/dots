-- SPDX-License-Identifier: GPL-3.0-or-later
-- Input and devices.

hl.config({
    -- Match SUPER+Page_Up/Page_Down (r-1/r+1) so swipes can reach
    -- adjacent workspaces even after their last window closes.
    gestures = {
        workspace_swipe_use_r = true,
    },
    input = {
        -- US, Bulgarian (phonetic) and German. ALT+SHIFT cycles them inside
        -- xkb itself (works everywhere, even with no bind registered); SUPER+ALT+K
        -- and a click on the island's layout pill do the same via hyprctl.
        kb_layout    = "us,bg,de",
        kb_variant   = ",phonetic,",
        kb_model     = "",
        kb_options   = "grp:alt_shift_toggle",
        kb_rules     = "",
        follow_mouse = 1,
        sensitivity  = 0,
        touchpad = {
            natural_scroll = false,
            -- Right click by finger count, not by where you press: two fingers
            -- pressed anywhere = right, three = middle. libinput can't combine this
            -- with the bottom-corner areas; it's one or the other.
            clickfinger_behavior = true,
            -- Tapping works the same way: 1 finger left, 2 right, 3 middle.
            tap_to_click   = true,
            tap_button_map = "lrm",
        },
    },
})

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.gesture({ fingers = 3, direction = "pinch", action = "cursor_zoom", mode = "live" })

-- Run discrete actions once on release, ignoring cancelled swipes.
local function swipe(fingers, direction, run)
    hl.gesture({
        fingers = fingers, direction = direction,
        action = { finish = function(event)
            if not event.cancelled then run() end
        end },
    })
end

local island = os.getenv("HOME") .. "/.config/hypr/scripts/island-or.sh open "
swipe(3, "down", function() hl.exec_cmd(island .. "overview") end)
swipe(3, "up", function() hl.dispatch(hl.dsp.workspace.toggle_special("scratch")) end)
swipe(4, "down", function() hl.exec_cmd(island .. "launcher -- fuzzel") end)
swipe(4, "up", function() hl.exec_cmd(island .. "control") end)

-- Follow the window in the same direction as a three-finger workspace swipe.
swipe(4, "left", function() hl.dispatch(hl.dsp.window.move({ workspace = "r+1" })) end)
swipe(4, "right", function() hl.dispatch(hl.dsp.window.move({ workspace = "r-1" })) end)
