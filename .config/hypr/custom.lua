-- SPDX-License-Identifier: GPL-3.0-or-later
-- Personal tweaks, loaded last (after keybinds). Put experiments here so the
-- core modules stay clean. A failure here never breaks the rest.
--
-- Example:
--   hl.config({ decoration = { rounding = 14 } })

-- Float Thunderbird calendar reminders without changing the mail window.
hl.window_rule({
    name = "thunderbird-reminders",
    match = {
        class = "^org[.]mozilla[.]Thunderbird$",
        title = "(?i).*reminder.*",
    },
    float = true,
    center = true,
    size = "600 400",
})
