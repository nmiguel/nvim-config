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

-- Yank current buffer's file path: relative to cwd / absolute
local function yank_path(modifier)
	local path = vim.fn.expand("%" .. modifier)
	if path == "" then
		vim.notify("Buffer has no file path", vim.log.levels.WARN)
		return
	end
	vim.fn.setreg("+", path)
	vim.notify("Yanked: " .. path)
end
map("n", "<leader>yp", function() yank_path(":.") end)
map("n", "<leader>yP", function() yank_path(":p") end)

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

local function has_file_win(node)
	if node[1] == "leaf" then
		return is_file_win(node[2])
	end
	return vim.iter(node[2]):any(has_file_win)
end

-- Special windows to pin along the split axis so 'equalalways' leaves their size alone.
-- Vim treats a row as fixed-height if ANY child is (a col only if ALL are), and the
-- reverse for width, so a pin is dropped when it would freeze a frame holding a file
-- window: e.g. a full-height sidebar must still give up height for a horizontal split.
local function special_pins(vertical)
	local any_kind = vertical and "col" or "row"
	local pins = {}
	local function freezes_file(node) -- returns: frame is fixed, frame freezes a file window
		if node[1] == "leaf" then
			return pins[node[2]] or false, false
		end
		local any, all, bad = false, true, false
		for _, child in ipairs(node[2]) do
			local fixed, b = freezes_file(child)
			any, all, bad = any or fixed, all and fixed, bad or b
		end
		local fixed = (node[1] == any_kind) and any or all
		return fixed, bad or (fixed and has_file_win(node))
	end
	local layout = vim.fn.winlayout()
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if vim.api.nvim_win_get_config(win).relative == "" and not is_file_win(win) then
			pins[win] = true
			if select(2, freezes_file(layout)) then
				pins[win] = nil
			end
		end
	end
	return pins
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
		local vertical = direction == "h" or direction == "l"
		local fix_opt = vertical and "winfixwidth" or "winfixheight"
		local cross_opt = vertical and "winfixheight" or "winfixwidth"
		local pins = special_pins(vertical)
		local saved = {}
		for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
			if vim.api.nvim_win_get_config(win).relative == "" then
				saved[win] = { vim.wo[win].winfixwidth, vim.wo[win].winfixheight }
				-- the split only needs room along one axis, keep the other untouched
				vim.wo[win][cross_opt] = true
				if pins[win] then
					vim.wo[win][fix_opt] = true
				end
			end
		end
		local new
		local ok, err = pcall(vim.api.nvim_win_call, source, function()
			vim.cmd(split_cmds[direction].edge)
			new = vim.api.nvim_get_current_win()
			if vim.o.equalalways then
				vim.cmd.wincmd("=")
			end
		end)
		for win, fix in pairs(saved) do
			if vim.api.nvim_win_is_valid(win) then
				vim.wo[win].winfixwidth, vim.wo[win].winfixheight = fix[1], fix[2]
			end
		end
		if not ok then
			error(err)
		end
		vim.api.nvim_set_current_win(new)
	end, { silent = true })
end

for _, d in ipairs({ "h", "j", "k", "l" }) do
	smart_split("<C-" .. d .. ">", d)
end

