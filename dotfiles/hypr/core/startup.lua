-- Startup session layout: one app group per workspace.
--   1 terminal, 2 browser, 3 comms, 4 X, 11 clankers (side monitor)
-- Helium opens webapp windows from its already-running process, so windows are
-- placed as they open instead of through launch rules; only for the first
-- STARTUP_MS after login, after that apps open where they are launched.
local STARTUP_MS = 60000

local layout = {
	{ class = "^com%.mitchellh%.ghostty$", workspace = "1" },
	{ class = "^Helium$", title = "%- Helium$", workspace = "2" },
	{ class = "^com%.joaomendoncaa%.clankers$", workspace = "11" },
	{ class = "^org%.telegram%.desktop$", workspace = "3" },
	{ title = "^web%.whatsapp%.com_", workspace = "3" },
	{ title = "^mail%.proton%.me_", workspace = "3" },
	{ title = "^x%.com_", workspace = "4" },
}

local placing = false

hl.on("window.open", function(w)
	if not placing then
		return
	end

	local class, title = w.class or "", w.title or ""
	for _, target in ipairs(layout) do
		if (not target.class or class:match(target.class)) and (not target.title or title:match(target.title)) then
			hl.dispatch(
				hl.dsp.window.move({ window = "address:" .. w.address, workspace = target.workspace, follow = false })
			)
			return
		end
	end
end)

hl.on("hyprland.start", function()
	placing = true
	hl.timer(function()
		placing = false
	end, { timeout = STARTUP_MS, type = "oneshot" })

	hl.exec_cmd("uwsm app -- xdg-terminal-exec")
	hl.exec_cmd("omarchy-launch-browser")
	hl.exec_cmd("gtk-launch clankers")
	hl.exec_cmd("Telegram")

	-- The webapps reuse the browser above: give its singleton socket time to
	-- come up, otherwise each launch races it and starts its own instance.
	hl.timer(function()
		hl.exec_cmd("omarchy-launch-webapp https://web.whatsapp.com/")
		hl.exec_cmd("omarchy-launch-webapp https://mail.proton.me/u/0/inbox")
		hl.exec_cmd("omarchy-launch-webapp https://x.com/")
	end, { timeout = 2500, type = "oneshot" })
end)
