-- Most-recently-used workspace history for SUPER+TAB.
--
-- Hyprland's built-in "previous" workspace keeps every visited workspace,
-- including ones that are just always there (11 is the persistent dashboard
-- workspace on the vertical monitor). Visiting it would overwrite the real
-- last workspace, so 1 -> 11 -> 2 would toggle back to 11 instead of 1.
--
-- We keep our own MRU list and simply never record ignored workspaces.

local M = {}

local IGNORED = {
	[11] = true,
}

-- Workspace selectors, most recent first.
local history = {}

local function target_for(workspace)
	if not workspace or workspace.special then
		return nil
	end

	local id = workspace.id
	if IGNORED[id] then
		return nil
	end

	if type(id) == "number" and id > 0 then
		return tostring(id)
	end

	-- Named workspaces don't have a usable positive ID and need the
	-- "name:" prefix instead.
	if workspace.name and workspace.name ~= "" then
		return "name:" .. workspace.name
	end

	return nil
end

local function remember(workspace)
	local target = target_for(workspace)
	if not target then
		return
	end

	for i = #history, 1, -1 do
		if history[i] == target then
			table.remove(history, i)
		end
	end

	table.insert(history, 1, target)
end

hl.on("workspace.active", remember)

-- Returns the selector of the workspace to toggle to, or nil when there is
-- nowhere to go.
function M.previous()
	-- A config reload rebuilds the Lua state: seed from Hyprland's own
	-- one-step history so the first SUPER+TAB still does something useful.
	if #history == 0 then
		remember(hl.get_active_workspace())

		local last = hl.get_last_workspace()
		if target_for(last) then
			remember(last)
		else
			-- Hyprland's previous was an ignored workspace (e.g. 11); fall
			-- back to the previous workspace on the current monitor.
			remember(hl.get_last_workspace(hl.get_active_monitor()))
		end
	end

	local current = target_for(hl.get_active_workspace())

	-- Drop workspaces that no longer exist, so we never recreate an empty one.
	local pruned = {}
	for _, target in ipairs(history) do
		if target == current or hl.get_workspace(target) then
			pruned[#pruned + 1] = target
		end
	end
	history = pruned

	for _, target in ipairs(history) do
		if target ~= current then
			return target
		end
	end

	return nil
end

return M
