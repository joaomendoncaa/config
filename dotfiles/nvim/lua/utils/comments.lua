local M = {}

---@param row integer 0-based
---@return string|nil
local function line_at(row)
    return vim.api.nvim_buf_get_lines(0, row, row + 1, false)[1]
end

--- Whether {row} starts a comment line. Treesitter when possible, the
--- commentstring leader otherwise.
---@param row integer
---@return boolean
local function is_comment(row)
    local line = line_at(row)
    local col = line and line:find '%S'
    if not col then
        return false
    end

    local parsed, node = pcall(function()
        local parser = vim.treesitter.get_parser(0)
        parser:parse()
        return vim.treesitter.get_node { bufnr = 0, pos = { row, col - 1 } }
    end)

    if parsed and node then
        return node:type():find('comment', 1, true) ~= nil
    end

    local leader = vim.bo.commentstring:match '^(.-)%s*%%s'
    return leader ~= nil and leader ~= '' and line:match('^%s*' .. vim.pesc(leader)) ~= nil
end

--- Whether opening a line {direction} of {row} would land outside its comment
--- block.
---@param row integer
---@param direction integer
---@return boolean
local function plain_line(row, direction)
    return is_comment(row) and not is_comment(row + direction)
end

--- Drop {flag} from 'formatoptions' for this single keypress, then put it back
--- on the next tick. Vim still does the actual leader insertion.
---@param flag string
---@param keys string
---@return string
local function without(flag, keys)
    local current = vim.bo.formatoptions
    vim.bo.formatoptions = current:gsub(flag, '')
    vim.schedule(function()
        local now = vim.bo.formatoptions
        if not now:find(flag, 1, true) then
            vim.bo.formatoptions = now .. flag
        end
    end)

    return keys
end

--- Keys for `o` (direction 1) / `O` (direction -1): only keep the comment
--- leader when the new line lands between two comment lines.
---@param direction integer
---@return string
function M.open_line(direction)
    local row = vim.api.nvim_win_get_cursor(0)[1] - 1
    local keys = direction == 1 and 'o' or 'O'

    return plain_line(row, direction) and without('o', keys) or keys
end

--- Keys for <CR>: no comment leader when it would start the line below the
--- last comment line.
---@return string
function M.newline()
    local cursor = vim.api.nvim_win_get_cursor(0)
    local row, col = cursor[1] - 1, cursor[2]
    local line = line_at(row)

    return line and col >= #line and plain_line(row, 1) and without('r', '<CR>') or '<CR>'
end

return M
