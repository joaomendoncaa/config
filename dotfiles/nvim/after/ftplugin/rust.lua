-- Autopairs on pipes
vim.keymap.set('i', '|', function()
    local col = vim.api.nvim_win_get_cursor(0)[2]
    local line = vim.api.nvim_get_current_line()

    if line:sub(col + 1, col + 1) == '|' then
        return '<Right>'
    end

    local before = line:sub(1, col):gsub('%s+$', '')
    local word = before:match '(%w+)$'
    local open = before:find '[=(%[{,;:]$' or before:find '=>$' or (' move async static return break match '):find(' ' .. (word or '') .. ' ', 1, true)

    return open and '||<Left>' or '|'
end, { buffer = true, expr = true, replace_keycodes = true })
