local utils = require("core.utils")
local quake = require("core.quake")
local workspace_history = require("core.workspace_history")
local terminal = "uwsm app -- xdg-terminal-exec"
local bind = utils.bind
local SHELL = "/home/joao/lab/shell-gpui/bin/shell-gpui"
local HEX = "/home/joao/.local/bin/hex"
local DICTATION_SUBMIT = "/home/joao/.config.jmmm.sh/bin/dictation-submit"

-- Run a shell IPC action when the shell is up, otherwise a fallback command.
local function shell_or(fallback, target, method)
	return string.format(
		[[bash -c 'if pgrep -x shell-gpui >/dev/null || pgrep -x shell-blood >/dev/null; then %s ipc call %s %s; else %s; fi']],
		SHELL,
		target,
		method,
		fallback
	)
end

local function window_resize(dx, dy)
	return function()
		hl.dispatch(hl.dsp.window.resize({ x = dx, y = dy, relative = true }))
	end
end

hl.unbind("SUPER + W")
hl.unbind("SHIFT + F11")
hl.unbind("SUPER + SHIFT + V")
hl.unbind("SUPER + SHIFT + A")
hl.unbind("SUPER + SHIFT + T")
hl.unbind("SUPER + D")

bind("PRINT", "Screenshot", "capture-screenshot")
bind("SUPER + PRINT", "Color picker", "pkill hyprpicker || hyprpicker -a")
bind("SUPER + CTRL + PRINT", "Extract text (OCR) from screenshot", "capture-screenshot-text")

bind("SUPER + CTRL + Z", "Zoom in", function()
	local zoom = hl.get_config("cursor.zoom_factor") or 1
	hl.config({ cursor = { zoom_factor = zoom + 1 } })
end)

bind("SUPER + CTRL + ALT + Z", "Reset zoom", function()
	hl.config({ cursor = { zoom_factor = 1 } })
end)

bind("SUPER + SHIFT + Z", "Toggle zen mode", utils.shell_ipc("zen", "toggle"))

-- SUPER+D: tap toggles Hex, hold (>=400ms) is push-to-talk. A held utterance
-- auto-submits, a tap does not. ESC cancels for the whole dictation session
-- (gesture or tap/toggle): it discards the recording and kills the OSD.
-- SUPER+ESCAPE is hijacked while ESC is bound, since SUPER is held while
-- dictating.
local SUPER_D_KEYCODE = 40 -- xkb keycode for D (kernel 32 + 8)
local PTT_THRESHOLD_MS = 400

local ptt_state = "idle" -- idle | pending | hold
local toggle_active = false -- a tap-owned dictation session is still running
local ptt_timer = nil
local toggle_watch = nil
local toggle_seen_active = false
local toggle_ticks = 0
local esc_bound = false

local function hex_record(action)
	hl.exec_cmd(HEX .. " dictation " .. action)
end

-- Talk to the Hex daemon directly; the shell is only the OSD.
local function hex_state()
	local p = io.popen(HEX .. " status --json 2>/dev/null | /usr/bin/jq -r '.capture.state // empty'")
	local out = p and p:read("*a") or ""
	if p then
		p:close()
	end
	return out:gsub("%s", "")
end

-- While dictating on the speakers, drop the sink volume to near-silence so it
-- does not bleed into the microphone. The pre-dictation volume is saved in
-- $XDG_RUNTIME_DIR/shell-gpui-ducked-vol and restored when dictation ends.
local SPEAKERS_SINK = "alsa_output.usb-Logitech_Logi_Z407_00000000-01.analog-stereo"
local DUCK_VOLUME = "20%"
local DUCKED_VOL_FILE = "$XDG_RUNTIME_DIR/shell-gpui-ducked-vol"

local DUCK_CMD = 'sink="$(pactl get-default-sink)"; f="'
	.. DUCKED_VOL_FILE
	.. '"; if [ "$sink" = "'
	.. SPEAKERS_SINK
	.. '" ] && [ ! -f "$f" ]; then pactl get-sink-volume "$sink" | grep -o "[0-9]*%" | head -n1 > "$f"; pactl set-sink-volume "$sink" '
	.. DUCK_VOLUME
	.. "; fi"
local RESTORE_CMD = 'f="'
	.. DUCKED_VOL_FILE
	.. '"; if [ -f "$f" ]; then pactl set-sink-volume "'
	.. SPEAKERS_SINK
	.. '" "$(cat "$f")"; rm -f "$f"; fi'

local function run_sync(sh)
	local p = io.popen("bash -c '" .. sh .. "' 2>/dev/null")
	if p then
		p:read("*a")
		p:close()
	end
end

-- Power menu (global). Stored so PTT can temporarily disable it without
-- calling hl.unbind("SUPER + ESCAPE") which would also delete per-submap ESC
-- bindings (hl.unbind matches by displayKey, ignoring submap).
local power_menu_bind = hl.bind(
	"SUPER + ESCAPE",
	hl.dsp.exec_cmd(utils.shell_ipc("power-menu", "toggle")),
	{ description = "Power menu" }
)

-- PTT hijack binds. Created once, toggled via :set_enabled() instead of
-- hl.unbind/hl.bind to avoid nuking submap-scoped ESC keybinds.
local ptt_esc_bind = nil
local ptt_super_esc_bind = nil

-- Bind/unbind is deferred via hl.timer so it never mutates the keybind
-- list while Hyprland is walking it (same trick as the CTRL+N/P block).
local function unbind_escape()
	if not esc_bound then
		return
	end
	esc_bound = false
	hl.timer(function()
		if ptt_esc_bind then
			ptt_esc_bind:set_enabled(false)
		end
		if ptt_super_esc_bind then
			ptt_super_esc_bind:set_enabled(false)
		end
		if power_menu_bind then
			power_menu_bind:set_enabled(true)
		end
	end, { timeout = 1, type = "oneshot" })
end

-- ESC stays bound while any part of a dictation session is active.
local function dictation_active()
	return ptt_state ~= "idle" or toggle_active
end

local function ptt_end()
	ptt_state = "idle"
	if ptt_timer then
		ptt_timer:set_enabled(false)
	end
	-- A tap keeps dictation (and therefore ESC) alive after the release.
	if not toggle_active then
		unbind_escape()
	end
end

local TOGGLE_POLL_MS = 250
local TOGGLE_START_GRACE_TICKS = 40 -- ~10s for the daemon to flip to recording

local function stop_toggle_watch()
	toggle_seen_active = false
	toggle_ticks = 0
	if toggle_watch then
		toggle_watch:set_enabled(false)
	end
end

-- Poll the state file while a tap/toggle session owns dictation. Wait for an
-- active phase first: the daemon flips to "recording" asynchronously.
local function start_toggle_watch()
	toggle_seen_active = false
	toggle_ticks = 0
	if toggle_watch then
		toggle_watch:set_enabled(true)
		return
	end
	toggle_watch = hl.timer(function()
		if not toggle_active then
			stop_toggle_watch()
			return
		end
		toggle_ticks = toggle_ticks + 1
		local state = hex_state()
		if state == "recording" or state == "transcribing" then
			toggle_seen_active = true
		elseif toggle_seen_active or toggle_ticks > TOGGLE_START_GRACE_TICKS then
			-- Session finished (or never started): hand ESC back.
			toggle_active = false
			stop_toggle_watch()
			unbind_escape()
		end
	end, { timeout = TOGGLE_POLL_MS, type = "repeat" })
end

local function ptt_cancel()
	if not dictation_active() then
		return
	end
	toggle_active = false
	ptt_end()
	stop_toggle_watch()
	hex_record("cancel")
	run_sync(RESTORE_CMD)
end

local function ensure_ptt_binds()
	if ptt_esc_bind then
		return
	end
	ptt_super_esc_bind = hl.bind("SUPER + ESCAPE", function()
		ptt_cancel()
		if hl.get_current_submap() ~= "" then
			hl.dispatch(hl.dsp.submap("reset"))
		end
	end, { description = "Dictation: cancel (ESC)", submap_universal = true })
	ptt_esc_bind = hl.bind("ESCAPE", function()
		ptt_cancel()
		if hl.get_current_submap() ~= "" then
			hl.dispatch(hl.dsp.submap("reset"))
		end
	end, { description = "Dictation: cancel (ESC)", submap_universal = true })
	ptt_esc_bind:set_enabled(false)
	ptt_super_esc_bind:set_enabled(false)
end

local function bind_escape()
	if esc_bound then
		return
	end
	esc_bound = true
	hl.timer(function()
		if power_menu_bind then
			power_menu_bind:set_enabled(false)
		end
		ensure_ptt_binds()
		if ptt_esc_bind then
			ptt_esc_bind:set_enabled(true)
		end
		if ptt_super_esc_bind then
			ptt_super_esc_bind:set_enabled(true)
		end
	end, { timeout = 1, type = "oneshot" })
end

ensure_ptt_binds()

hl.bind("SUPER + D", function()
	if ptt_state ~= "idle" then
		return
	end
	ptt_state = "pending"
	bind_escape()
	if toggle_active then
		-- A tap-owned session is running; this press only waits for the tap
		-- that stops it, so do not arm the hold timer.
		return
	end
	ptt_timer = hl.timer(function()
		if ptt_state ~= "pending" then
			return
		end
		ptt_state = "hold"
		run_sync(DUCK_CMD)
		hex_record("start")
	end, { timeout = PTT_THRESHOLD_MS, type = "oneshot" })
end, { description = "Dictate (tap: toggle, hold: push-to-talk)" })

hl.on("input.keyboard.key", function(keycode, _, state)
	if keycode ~= SUPER_D_KEYCODE or state ~= 0 then
		return
	end
	if ptt_state == "pending" then
		if toggle_active then
			-- Second tap: stop the session that outlives the key release.
			-- Keep ESC bound; the watch unbinds it once Hex is idle again.
			ptt_end()
			hex_record("stop")
			run_sync(RESTORE_CMD)
		else
			-- First tap: start a session that outlives the key release, and
			-- poll until Hex is idle again (covers recording and transcription).
			toggle_active = true
			ptt_end()
			run_sync(DUCK_CMD)
			hex_record("start")
			start_toggle_watch()
		end
	elseif ptt_state == "hold" then
		ptt_end()
		-- Held utterances auto-submit; tap/toggle ones do not. Start the
		-- watcher while this recording is still open, so it snapshots the
		-- previous History entry instead of racing the new one.
		hl.exec_cmd(DICTATION_SUBMIT)
		hex_record("stop")
		run_sync(RESTORE_CMD)
	end
end)
bind("SUPER + F", "Full screen", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
hl.bind("SUPER + SHIFT + V", hl.dsp.window.float({ action = "toggle" }), { description = "Toggle Float" })
hl.bind(
	"SUPER + ALT + RETURN",
	hl.dsp.exec_cmd('uwsm-app -- xdg-terminal-exec --dir="$(omarchy-cmd-terminal-cwd)" tmux attach'),
	{ description = "Tmux" }
)
hl.bind(
	"ALT + PRINT",
	hl.dsp.exec_cmd("$HOME/.config.jmmm.sh/bin/toggle-record-screen"),
	{ description = "Record Screen" }
)
hl.bind(
	"SUPER + SHIFT + R",
	hl.dsp.exec_cmd("$HOME/.config.jmmm.sh/bin/toggle-obs-record"),
	{ description = "Toggle OBS Record" }
)
hl.bind(
	"SUPER + V",
	hl.dsp.exec_cmd(utils.shell_ipc("launcher", "openClipboard")),
	{ description = "Clipboard Manager" }
)
hl.bind("SUPER + S", hl.dsp.layout("togglesplit"), { description = "Toggle Split" })
bind(
	"SUPER + SHIFT + grave",
	"Move window to Quake",
	hl.dsp.window.move({ workspace = "special:quake", follow = false })
)
-- Code fallback: physical key left of 1 (works regardless of layout, where grave may be \ or « on PT)
bind("SUPER + code:49", "Quake", quake.toggle)
bind(
	"SUPER + SHIFT + code:49",
	"Move window to Quake",
	hl.dsp.window.move({ workspace = "special:quake", follow = false })
)
hl.bind(
	"SUPER + RETURN",
	hl.dsp.exec_cmd(terminal .. " --dir=$(omarchy-cmd-terminal-cwd)"),
	{ description = "Terminal" }
)
hl.bind("SUPER + Q", hl.dsp.window.close(), { description = "Close window" })
hl.bind("SUPER + E", hl.dsp.exec_cmd("uwsm app -- nautilus --new-window"), { description = "File manager" })
hl.bind("SUPER + B", hl.dsp.exec_cmd("omarchy-launch-browser"), { description = "Browser" })
hl.bind(
	"SUPER + M",
	hl.dsp.exec_cmd('omarchy-launch-webapp "https://music.youtube.com"'),
	{ description = "Youtube Music" }
)
hl.bind(
	"SUPER + SHIFT + M",
	hl.dsp.exec_cmd(utils.shell_ipc("launcher", "openMemes")),
	{ description = "Memes" }
)
hl.bind(
	"SUPER + SHIFT + B",
	hl.dsp.exec_cmd("omarchy-launch-webapp 'http://localhost:3000'"),
	{ description = "Development Browser" }
)
hl.bind("SUPER + SHIFT + W", hl.dsp.exec_cmd("steam steam://rungameid/230410"), { description = "Launch Warframe" })
hl.bind(
	"SUPER + SHIFT + A",
	hl.dsp.exec_cmd('omarchy-launch-webapp "https://chatgpt.com"'),
	{ description = "Launch ChatGPT" }
)
hl.bind(
	"SUPER + SHIFT + T",
	hl.dsp.exec_cmd('omarchy-launch-webapp "https://translate.google.pt/?sl=auto&tl=en&op=translate"'),
	{ description = "Launch Translator" }
)
hl.bind(
	"SUPER + SPACE",
	hl.dsp.exec_cmd(shell_or(SHELL .. " --launcher", "launcher", "toggle")),
	{ description = "Open Launcher" }
)
hl.bind(
	"SUPER + SHIFT + SPACE",
	hl.dsp.exec_cmd("/home/joao/lab/shell-blood/shell toggle"),
	{ description = "Swap shell-gpui / shell-blood" }
)
hl.bind(
	"SUPER + SHIFT + C",
	hl.dsp.exec_cmd("/home/joao/lab/shell-blood/canvas"),
	{ description = "Canvas" }
)
bind(
	"SUPER + CTRL + SPACE",
	"Background switcher",
	shell_or("omarchy-menu background", "launcher", "openBackground")
)

hl.bind("SUPER + H", hl.dsp.focus({ direction = "l" }), { description = "Focus Left" })
hl.bind("SUPER + L", hl.dsp.focus({ direction = "r" }), { description = "Focus Right" })
hl.bind("SUPER + K", hl.dsp.focus({ direction = "u" }), { description = "Focus Up" })
hl.bind("SUPER + J", hl.dsp.focus({ direction = "d" }), { description = "Focus Down" })

hl.bind("SUPER + SHIFT + H", hl.dsp.window.swap({ direction = "l" }), { description = "Swap Left" })
hl.bind("SUPER + SHIFT + L", hl.dsp.window.swap({ direction = "r" }), { description = "Swap Right" })
hl.bind("SUPER + SHIFT + K", hl.dsp.window.swap({ direction = "u" }), { description = "Swap Up" })
hl.bind("SUPER + SHIFT + J", hl.dsp.window.swap({ direction = "d" }), { description = "Swap Down" })

hl.bind("SUPER + CTRL + H", window_resize(-80, 0), { description = "Resize Left", repeating = true })
hl.bind("SUPER + CTRL + L", window_resize(80, 0), { description = "Resize Right", repeating = true })
hl.bind("SUPER + CTRL + K", window_resize(0, -80), { description = "Resize Up", repeating = true })
hl.bind("SUPER + CTRL + J", window_resize(0, 80), { description = "Resize Down", repeating = true })

hl.bind("SUPER + TAB", function()
	local target = workspace_history.previous()
	if target then
		hl.dispatch(hl.dsp.focus({ workspace = target }))
	end
end, { description = "Switch to last visited workspace" })
hl.bind("SUPER + CTRL + TAB", hl.dsp.focus({ workspace = "e+1" }), { description = "Next workspace" })

hl.define_submap("toggles", "reset", function()
	hl.bind("T", function()
		hl.dispatch(
			hl.dsp.exec_cmd(
				[[bash -c 'if [ "$(omarchy-theme-current)" = "Snow" ]; then omarchy-theme-set mars; else omarchy-theme-set snow; fi']]
			)
		)
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Toggle theme" })
	hl.bind("S", function()
		hl.dispatch(hl.dsp.exec_cmd("$HOME/.config.jmmm.sh/bin/toggle-sink"))
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Toggle sink" })
	hl.bind("A", function()
		hl.dispatch(hl.dsp.exec_cmd("pamixer -t"))
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Toggle audio mute" })
	hl.bind("ESCAPE", hl.dsp.submap("reset"), { description = "Exit submap (ESC)" })
end)
hl.bind("SUPER + T", hl.dsp.submap("toggles"), { description = "Enter toggles submap" })

-- Twitter submap (SUPER + X): launch, x.com, pro.x.com.
hl.define_submap("twitter", "reset", function()
	hl.bind("X", function()
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus-webapp "X" "https://x.com"'))
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus-webapp "X Pro" "https://pro.x.com"'))
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Launch Twitter" })
	hl.bind("T", function()
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus-webapp "X" "https://x.com"'))
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Open X/Twitter" })
	hl.bind("P", function()
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus-webapp "X Pro" "https://pro.x.com"'))
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Open X Pro" })
	hl.bind("ESCAPE", hl.dsp.submap("reset"), { description = "Exit submap (ESC)" })
end)
hl.bind("SUPER + X", hl.dsp.submap("twitter"), { description = "Enter twitter submap" })

-- Comms submap (SUPER + C): chat, messages, discord, mail, whatsapp, telegram.
hl.define_submap("comms", "reset", function()
	hl.bind("C", function()
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus-webapp "Discord" "https://discord.com/channels/"'))
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus-webapp "WhatsApp" "https://web.whatsapp.com/"'))
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus "Telegram" "Telegram"'))
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus-webapp "Proton Mail" "https://mail.proton.me/u/0/inbox"'))
		hl.dispatch(
			hl.dsp.exec_cmd(
				'omarchy-launch-or-focus-webapp "Google Messages" "https://messages.google.com/web/conversations"'
			)
		)
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Launch comms" })
	hl.bind("G", function()
		hl.dispatch(
			hl.dsp.exec_cmd(
				'omarchy-launch-or-focus-webapp "Google Messages" "https://messages.google.com/web/conversations"'
			)
		)
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Google Messages" })
	hl.bind("D", function()
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus-webapp "Discord" "https://discord.com/channels/"'))
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Discord" })
	hl.bind("P", function()
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus-webapp "Proton Mail" "https://mail.proton.me/u/0/inbox"'))
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Proton Mail" })
	hl.bind("W", function()
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus-webapp "WhatsApp" "https://web.whatsapp.com/"'))
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "WhatsApp" })
	hl.bind("T", function()
		hl.dispatch(hl.dsp.exec_cmd('omarchy-launch-or-focus "Telegram" "Telegram"'))
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Telegram" })
	hl.bind("ESCAPE", hl.dsp.submap("reset"), { description = "Exit submap (ESC)" })
end)
hl.bind("SUPER + C", hl.dsp.submap("comms"), { description = "Enter comms submap" })

-- Push submap state to the shell bar (left-side indicator)
hl.on("keybinds.submap", function(submap)
	if submap == "" then
		hl.exec_cmd(utils.shell_ipc("submap", "clear"))
	else
		hl.exec_cmd(utils.shell_ipc("submap", "set", submap))
	end
end)

hl.on("hyprland.start", function()
	local cur = hl.get_current_submap()
	if cur == "" then
		hl.exec_cmd(utils.shell_ipc("submap", "clear"))
	else
		hl.exec_cmd(utils.shell_ipc("submap", "set", cur))
	end
end)

hl.window_rule({
	name = "opencode-panel",
	match = { class = "com\\.mitchellh\\.ghostty\\.opencode" },
	size = "300 0",
})

hl.bind("SUPER + A", function()
	local current = hl.get_active_workspace()
	if not current then
		return
	end
	local wins = hl.get_windows({ class = "com\\.mitchellh\\.ghostty\\.opencode", workspace = current.name })
	if #wins > 0 then
		for _, win in ipairs(wins) do
			hl.dispatch(hl.dsp.window.close({ window = win }))
		end
	else
		hl.dispatch(hl.dsp.layout("preselect r"))
		hl.dispatch(
			hl.dsp.exec_cmd(
				"ghostty --class=com.mitchellh.ghostty.opencode --working-directory=/home/joao/lab/chat -e /home/joao/.opencode/bin/opencode"
			)
		)
	end
end, { description = "Toggle AI assistant panel" })

bind("XF86AudioRaiseVolume", "Volume up", "audio-output-volume raise", { locked = true, repeating = true })
bind("XF86AudioLowerVolume", "Volume down", "audio-output-volume lower", { locked = true, repeating = true })
bind("XF86AudioMute", "Mute", "audio-output-volume mute-toggle", { locked = true })
bind("XF86AudioMicMute", "Mute microphone", "omarchy-audio-input-mute", { locked = true })
bind("XF86MonBrightnessUp", "Brightness up", "omarchy-brightness-display +5%", { locked = true, repeating = true })
bind("XF86MonBrightnessDown", "Brightness down", "omarchy-brightness-display 5%-", { locked = true, repeating = true })
bind(
	"SHIFT + XF86MonBrightnessUp",
	"Brightness maximum",
	"omarchy-brightness-display 100%",
	{ locked = true, repeating = true }
)
bind(
	"SHIFT + XF86MonBrightnessDown",
	"Brightness minimum",
	"omarchy-brightness-display 1%",
	{ locked = true, repeating = true }
)
bind(
	"XF86KbdBrightnessUp",
	"Keyboard brightness up",
	"omarchy-brightness-keyboard up",
	{ locked = true, repeating = true }
)
bind(
	"XF86KbdBrightnessDown",
	"Keyboard brightness down",
	"omarchy-brightness-keyboard down",
	{ locked = true, repeating = true }
)
bind("XF86KbdLightOnOff", "Keyboard backlight cycle", "omarchy-brightness-keyboard cycle", { locked = true })
utils.omarchy_bind_toggle("XF86TouchpadToggle", "Toggle touchpad", "touchpad", { locked = true })
bind("XF86TouchpadOn", "Enable touchpad", "omarchy-toggle-touchpad on", { locked = true })
bind("XF86TouchpadOff", "Disable touchpad", "omarchy-toggle-touchpad off", { locked = true })

bind("ALT + XF86AudioRaiseVolume", "Volume up precise", "audio-output-volume +1", { locked = true, repeating = true })
bind("ALT + XF86AudioLowerVolume", "Volume down precise", "audio-output-volume -1", { locked = true, repeating = true })
bind(
	"ALT + XF86MonBrightnessUp",
	"Brightness up precise",
	"omarchy-brightness-display +1%",
	{ locked = true, repeating = true }
)
bind(
	"ALT + XF86MonBrightnessDown",
	"Brightness down precise",
	"omarchy-brightness-display 1%-",
	{ locked = true, repeating = true }
)

bind("XF86AudioNext", "Next track", "playerctl next", { locked = true })
bind("XF86AudioPause", "Pause", "playerctl play-pause", { locked = true })
bind("XF86AudioPlay", "Play", "playerctl play-pause", { locked = true })
bind("XF86AudioPrev", "Previous track", "playerctl prev", { locked = true })

bind("SHIFT + XF86AudioMute", "Switch audio output", "omarchy-audio-output-switch", { locked = true })
bind("SHIFT + XF86AudioPause", "Switch media source", "omarchy-audio-source-switch", { locked = true })
bind("SHIFT + XF86AudioPlay", "Switch media source", "omarchy-audio-source-switch", { locked = true })

bind("SUPER + W", "Close window", hl.dsp.window.close())
bind("CTRL + ALT + DELETE", "Close all windows", "qs-power-window-close-all")

bind("SUPER + CTRL + F", "Tiled full screen", "omarchy-hyprland-window-tiled-fullscreen-toggle")
bind("SUPER + ALT + F", "Full width", hl.dsp.window.fullscreen({ mode = "maximized" }))
bind("SUPER + O", "Pop window out (float & pin)", "omarchy-hyprland-window-pop")
bind("SUPER + ALT + Home", "Save window width", "omarchy-hyprland-window-width save")
bind("SUPER + Home", "Restore window width", "omarchy-hyprland-window-width restore")
bind("SUPER + LEFT", "Focus on left window", hl.dsp.focus({ direction = "l" }))
bind("SUPER + RIGHT", "Focus on right window", hl.dsp.focus({ direction = "r" }))
bind("SUPER + UP", "Focus on above window", hl.dsp.focus({ direction = "u" }))
bind("SUPER + DOWN", "Focus on below window", hl.dsp.focus({ direction = "d" }))

for workspace = 1, 10 do
	local key = "code:" .. tostring(workspace + 9)
	bind("SUPER + " .. key, "Switch to workspace " .. workspace, hl.dsp.focus({ workspace = tostring(workspace) }))
	bind(
		"SUPER + SHIFT + " .. key,
		"Move window to workspace " .. workspace,
		hl.dsp.window.move({ workspace = tostring(workspace) })
	)
	bind(
		"SUPER + SHIFT + ALT + " .. key,
		"Move window silently to workspace " .. workspace,
		hl.dsp.window.move({ workspace = tostring(workspace), follow = false })
	)
end

bind("SUPER + SHIFT + TAB", "Previous workspace", hl.dsp.focus({ workspace = "e-1" }))

bind("SUPER + SHIFT + ALT + LEFT", "Move workspace to left monitor", hl.dsp.workspace.move({ monitor = "l" }))
bind("SUPER + SHIFT + ALT + RIGHT", "Move workspace to right monitor", hl.dsp.workspace.move({ monitor = "r" }))
bind("SUPER + SHIFT + ALT + UP", "Move workspace to up monitor", hl.dsp.workspace.move({ monitor = "u" }))
bind("SUPER + SHIFT + ALT + DOWN", "Move workspace to down monitor", hl.dsp.workspace.move({ monitor = "d" }))

bind("SUPER + SHIFT + LEFT", "Swap window to the left", hl.dsp.window.swap({ direction = "l" }))
bind("SUPER + SHIFT + RIGHT", "Swap window to the right", hl.dsp.window.swap({ direction = "r" }))
bind("SUPER + SHIFT + UP", "Swap window up", hl.dsp.window.swap({ direction = "u" }))
bind("SUPER + SHIFT + DOWN", "Swap window down", hl.dsp.window.swap({ direction = "d" }))

local function cycle_window(next)
	return function()
		hl.dispatch(hl.dsp.window.cycle_next({ next = next }))
		hl.dispatch(hl.dsp.window.bring_to_top())
	end
end

bind("ALT + TAB", "Cycle next window", cycle_window(true))
bind("ALT + SHIFT + TAB", "Cycle previous window", cycle_window(false))
bind("CTRL + ALT + TAB", "Focus on next monitor", hl.dsp.focus({ monitor = "+1" }))
bind("CTRL + ALT + SHIFT + TAB", "Focus on previous monitor", hl.dsp.focus({ monitor = "-1" }))

bind("SUPER + code:20", "Expand window left", window_resize(-100, 0))
bind("SUPER + code:21", "Shrink window left", window_resize(100, 0))
bind("SUPER + SHIFT + code:20", "Shrink window up", window_resize(0, -100))
bind("SUPER + SHIFT + code:21", "Expand window down", window_resize(0, 100))

bind("SUPER + ALT + code:20", "Expand window left a little", window_resize(-25, 0))
bind("SUPER + ALT + code:21", "Shrink window left a little", window_resize(25, 0))
bind("SUPER + SHIFT + ALT + code:20", "Shrink window up a little", window_resize(0, -25))
bind("SUPER + SHIFT + ALT + code:21", "Expand window down a little", window_resize(0, 25))

bind("SUPER + CTRL + code:20", "Expand window left a lot", window_resize(-300, 0))
bind("SUPER + CTRL + code:21", "Shrink window left a lot", window_resize(300, 0))
bind("SUPER + CTRL + SHIFT + code:20", "Shrink window up a lot", window_resize(0, -300))
bind("SUPER + CTRL + SHIFT + code:21", "Expand window down a lot", window_resize(0, 300))

-- Wheel up (mouse_up) zooms in, wheel down (mouse_down) zooms out.
-- Hyprland names these by scroll delta sign, not by direction on screen.
bind("SUPER + mouse_up", "Zoom in", function()
	local zoom = hl.get_config("cursor.zoom_factor") or 1
	hl.config({ cursor = { zoom_factor = zoom + 1.5 } })
end)
bind("SUPER + mouse_down", "Zoom out", function()
	local zoom = hl.get_config("cursor.zoom_factor") or 1
	hl.config({ cursor = { zoom_factor = math.max(1, zoom - 1.5) } })
end)

bind("SUPER + mouse:272", "Move window", hl.dsp.window.drag(), { mouse = true })
bind("SUPER + mouse:273", "Resize window", hl.dsp.window.resize(), { mouse = true })

bind("SUPER + G", "Toggle window grouping", hl.dsp.group.toggle())
bind("SUPER + ALT + G", "Move active window out of group", hl.dsp.window.move({ out_of_group = true }))

-- Agents' detached browser lives on special:agents (see agent-browser).
-- Peek at it without leaving the current workspace.
bind("SUPER + ALT + A", "Peek agent workspace", function()
	hl.dispatch(hl.dsp.workspace.toggle_special("agents"))
end)

bind("SUPER + ALT + LEFT", "Move window to group on left", hl.dsp.window.move({ into_group = "l" }))
bind("SUPER + ALT + RIGHT", "Move window to group on right", hl.dsp.window.move({ into_group = "r" }))
bind("SUPER + ALT + UP", "Move window to group on top", hl.dsp.window.move({ into_group = "u" }))
bind("SUPER + ALT + DOWN", "Move window to group on bottom", hl.dsp.window.move({ into_group = "d" }))

bind("SUPER + ALT + TAB", "Next window in group", hl.dsp.group.next())
bind("SUPER + ALT + SHIFT + TAB", "Previous window in group", hl.dsp.group.prev())

bind("SUPER + CTRL + LEFT", "Move grouped window focus left", hl.dsp.group.prev())
bind("SUPER + CTRL + RIGHT", "Move grouped window focus right", hl.dsp.group.next())

bind("SUPER + ALT + mouse_down", "Next window in group", hl.dsp.group.next())
bind("SUPER + ALT + mouse_up", "Previous window in group", hl.dsp.group.prev())

for index = 1, 5 do
	bind(
		"SUPER + ALT + code:" .. tostring(index + 9),
		"Switch to group window " .. index,
		hl.dsp.group.active({ index = index })
	)
end

bind("SUPER + code:61", "Monitor scaling up", "omarchy-hyprland-monitor-scaling up")
bind("SUPER + ALT + code:61", "Monitor scaling down", "omarchy-hyprland-monitor-scaling down")

-- Dynamic CTRL+N/P: only intercept when helium is focused.
-- Layer shell surfaces (shell popups) can't receive forwarded keys
-- via send_key_state("activewindow"), so we unbind when a layer opens,
-- letting the keystroke reach the surface natively.
-- bind/unbind are deferred via hl.timer to avoid iterator invalidation
-- if the event fires during CKeybindManager::handleKeybinds.
do
	local bound = false

	local function bind_nav()
		if bound then
			return
		end
		bind("CTRL + N", "Helium: Down", function()
			utils.send_shortcut_once("", "Down")()
		end, { repeating = true })
		bind("CTRL + P", "Helium: Up", function()
			utils.send_shortcut_once("", "Up")()
		end, { repeating = true })
		bound = true
	end

	local function unbind_nav()
		if not bound then
			return
		end
		hl.unbind("CTRL + N")
		hl.unbind("CTRL + P")
		bound = false
	end

	hl.on("window.active", function(window)
		if window and window.class and window.class:lower() == "helium" then
			hl.timer(bind_nav, { timeout = 1, type = "oneshot" })
		else
			hl.timer(unbind_nav, { timeout = 1, type = "oneshot" })
		end
	end)

	hl.on("layer.opened", function()
		hl.timer(unbind_nav, { timeout = 1, type = "oneshot" })
	end)

	hl.on("layer.closed", function()
		hl.timer(function()
			local w = hl.get_active_window()
			if w and w.class and w.class:lower() == "helium" then
				bind_nav()
			end
		end, { timeout = 1, type = "oneshot" })
	end)

	-- Reload while Helium is focused fires no window.active, so check once at start.
	hl.on("hyprland.start", function()
		hl.timer(function()
			local w = hl.get_active_window()
			if w and w.class and w.class:lower() == "helium" then
				bind_nav()
			end
		end, { timeout = 500, type = "oneshot" })
	end)
end

-- Blur the desktop behind the Superbar. Panels rely on the full-screen
-- `shell-blur` layer alone: giving `shell-panel` its own blur rule made the
-- area below y=40 double-blurred and left a visible band over the bar.
hl.layer_rule({ name = "shell-gpui-superbar-blur", match = { namespace = "^shell-superbar$" }, blur = true })
