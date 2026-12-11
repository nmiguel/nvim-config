vim.g.mapleader = " "

-- make all keymaps silent by default
local _keymap_set = vim.keymap.set
---@diagnostic disable-next-line: duplicate-set-field
vim.keymap.set = function(mode, lhs, rhs, opts)
	opts = opts or {}
	opts.silent = opts.silent ~= false
	return _keymap_set(mode, lhs, rhs, opts)
end

local map = vim.keymap.set

map("i", "<C-H>", "<C-W>")
map("n", "<leader>oe", "<cmd>silent !xdg-open %:h<cr>")

-- Toggle spell checking
map("n", "<leader>s", function()
	local current = vim.opt.spell:get()
	vim.opt.spell = not current
	vim.notify("Spell checking " .. (vim.opt.spell:get() and "enabled" or "disabled"), vim.log.levels.INFO)
end)

map("v", "K", ":m '<-2<CR>gv=gv")
map("v", "J", ":m '>+1<CR>gv=gv")

-- map("n", "J", "mzJ`z$")
map("n", "<C-d>", "<C-d>zz")
map("n", "<C-u>", "<C-u>zz")
map("n", "n", "nzzzv")
map("n", "N", "Nzzzv")
map("n", "G", "Gzzzv")

map("x", "<leader>p", [["_dP]])

map({ "n", "v" }, "<leader>y", [["+y]])
map("n", "<leader>Y", [["+Y]])

-- map("n", "Q", "<c-v>")
map("n", "<leader>p", "<nop>") -- I press this so much before deciding on telescope
map("n", "<leader>/", "<cmd>nohlsearch<cr>")

-- Clear cursors
map("n", "<leader>q", function()
	local mc_ns = vim.api.nvim_create_namespace("nvim.multicursor")
	vim.api.nvim_buf_clear_namespace(0, mc_ns, 0, -1)
end)

map("v", "gk", ":norm gcc<CR>")

map("v", ">", ">gv")
map("v", "<", "<gv")

map("n", "j", "gj", { noremap = true })
map("n", "k", "gk", { noremap = true })
map("n", "gp", "`[v`]", { noremap = true })

-- non-file filetypes that are still fine to duplicate
local splittable_ft = { oil = true }

local function is_file_win(win)
	local buf = vim.api.nvim_win_get_buf(win)
	return vim.api.nvim_win_get_config(win).relative == ""
		and (vim.bo[buf].buftype == "" or splittable_ft[vim.bo[buf].filetype] or false)
end

-- previous window if it holds a file, otherwise any file window in the tab
local function file_win()
	local prev = vim.fn.win_getid(vim.fn.winnr("#"))
	if prev ~= 0 and is_file_win(prev) then
		return prev
	end
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if is_file_win(win) then
			return win
		end
	end
end

local split_cmds = {
	h = { here = "leftabove vsplit", edge = "topleft vsplit" },
	j = { here = "rightbelow split", edge = "botright split" },
	k = { here = "leftabove split", edge = "topleft split" },
	l = { here = "rightbelow vsplit", edge = "botright vsplit" },
}

local function smart_split(key, direction)
	map("n", key, function()
		local curwin = vim.api.nvim_get_current_win()
		vim.cmd.wincmd(direction)
		if curwin ~= vim.api.nvim_get_current_win() then
			return -- moved to an existing window
		end
		if vim.api.nvim_win_get_config(curwin).relative ~= "" then
			return -- never split from a float
		end
		if is_file_win(curwin) then
			vim.cmd(split_cmds[direction].here)
			return
		end
		-- special buffer: split from a real file window instead, at the editor edge
		local source = file_win()
		if not source then
			return
		end
		local new
		vim.api.nvim_win_call(source, function()
			vim.cmd(split_cmds[direction].edge)
			new = vim.api.nvim_get_current_win()
		end)
		vim.api.nvim_set_current_win(new)
	end, { silent = true })
end

for _, d in ipairs({ "h", "j", "k", "l" }) do
	smart_split("<C-" .. d .. ">", d)
end

