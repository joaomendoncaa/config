local clipboard = require 'utils.clipboard'
local comments = require 'utils.comments'
local misc = require 'utils.misc'
local snippets = require 'core.snippets'
local strings = require 'utils.strings'

local key = require('utils.misc').key
local f = require('utils.misc').func

key('x', '<leader>j', strings.par, '[J]ustify text with Par')
key('n', '<Esc>', misc.escape_cursors, '[Esc]ape from search highlights and multicursors.')
key('n', '<leader>q', vim.diagnostic.open_float, '[Q]uickly show diagnostic error messages')
key('n', '<leader>Q', vim.diagnostic.setloclist, 'Open diagnostic [Q]uickfix list')
key('n', 'j', 'gj', '[J] Move down even in wrapped lines')
key('n', 'k', 'gk', '[K] Move up even in wrapped lines')
key('n', 'YY', clipboard.yank_buffer, '[Y]ank whole buffer')
key('x', 'p', [["_dP]], '[P]aste but preserve the clipboard buffer')
key('n', 'YP', clipboard.replace_with_yanked_and_write, '[P]aste yanked over buffer')
key({ 'n', 'i', 'v' }, '<C-s>', '<CMD>w<CR>', '[S]ave the current file')
key({ 'n', 'i', 'v' }, '<C-q>', misc.handle_save_quit, 'Save file and [Q]uit')
key('n', '<leader>cn', '<cmd>cnext<CR>', '[C]losed item [N]ext in quickfix list')
key('n', '<leader>cp', '<cmd>cprev<CR>', '[C]losed item [P]revious in quickfix list')
key('n', '<leader>cc', '<cmd>cclose<CR>', '[C]lose quickfix window')
key({ 'n', 't' }, '<C-M-h>', f(misc.resize_pane, 'left', 15), { expr = true, silent = true, desc = 'Smart resize left' })
key({ 'n', 't' }, '<C-M-l>', f(misc.resize_pane, 'right', 15), { expr = true, silent = true, desc = 'Smart resize right' })
key({ 'n', 't' }, '<C-M-k>', f(misc.resize_pane, 'up', 15), { expr = true, silent = true, desc = 'Smart resize up' })
key({ 'n', 't' }, '<C-M-j>', f(misc.resize_pane, 'down', 15), { expr = true, silent = true, desc = 'Smart resize down' })
key('n', 'so', misc.resort_md_list, 'Re-[S]ort markd[O]wn list')
key('n', '<leader>is', snippets.pick, '[S]nippet pick')
key({ 'n', 'i' }, '<C-.>', misc.yank_paste_and_keep_cursor_in_place, 'Duplicate line keeping [C]ursor in place')
key('n', 'o', f(comments.open_line, 1), { expr = true, desc = '[O]pen line below, continuing a comment only inside a block' })
key('n', 'O', f(comments.open_line, -1), { expr = true, desc = '[O]pen line above, continuing a comment only inside a block' })
key('i', '<CR>', comments.newline, { expr = true, replace_keycodes = true, desc = '[CR] Newline, continuing a comment only inside a block' })
