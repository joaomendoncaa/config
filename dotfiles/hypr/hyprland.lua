require("core.rules")
require("core.bindings")
require("core.env")

hl.on("hyprland.start", function()
	-- mako replaced by the shell's native notification server
	hl.exec_cmd("uwsm-app -- fcitx5 --disable notificationitem")
	hl.exec_cmd("uwsm-app -- swaybg -i ~/.config/omarchy/current/background -m fill")
	hl.exec_cmd("/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1")
	hl.exec_cmd("omarchy-cmd-first-run")
	hl.exec_cmd("systemctl --user import-environment $(env | cut -d'=' -f 1 | grep -vx HL_INITIAL_WORKSPACE_TOKEN)")
	hl.exec_cmd("dbus-update-activation-environment --systemd $(env | cut -d'=' -f 1 | grep -vx HL_INITIAL_WORKSPACE_TOKEN)")
	hl.exec_cmd("env -u HL_INITIAL_WORKSPACE_TOKEN uwsm app -- walker --gapplication-service")
	hl.exec_cmd("agent-browser")
	-- Ensure mako is stopped so the shell's NotificationServer gets the DBus name
	hl.exec_cmd("systemctl --user stop mako.service 2>/dev/null")
	-- Desktop shell is shell-gpui; it also starts hypridle (see
	-- ~/lab/shell-gpui/hypridle.conf). SUPER+SHIFT+SPACE restarts it.
	hl.exec_cmd("/home/joao/lab/shell-gpui/shell gpui")
	-- Resident canvas daemon: parses the document and shapes its text once,
	-- so the first SUPER+SHIFT+C opens in a few hundred ms, not a second.
	hl.exec_cmd("/home/joao/lab/shell-gpui/bin/shell-canvas daemon")
end)

hl.config((function()
	local config = {}
	for f in io.popen("ls " .. os.getenv("HOME") .. "/.config/hypr/config/"):lines() do
		-- Side-effect modules (hl.monitor, ...) return nothing;
		-- require yields true for those, which hl.config rejects as unknown keys.
		local mod = require("config." .. f:sub(1, -5))
		if type(mod) == "table" then
			config[f:sub(1, -5)] = mod
		end
	end
	return config
end)())

require("core.quake")
