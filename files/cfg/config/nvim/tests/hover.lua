-- Run through tests/hover.sh with the real configuration and installed plugins.
-- Reads the drawn screen cells, so it checks what conceal and render-markdown
-- leave visible instead of the buffer text.
vim.o.columns = 100
vim.o.lines = 30

local function screen_rows(win)
	-- The first buffer cell, which is inside a float's border.
	local origin = vim.fn.screenpos(win, 1, 1)
	local top, left = origin.row, origin.col
	local width = vim.api.nvim_win_get_width(win)
	local rows = {}
	for row = 0, vim.api.nvim_win_get_height(win) - 1 do
		local cells = {}
		for col = 0, width - 1 do
			cells[#cells + 1] = vim.fn.screenstring(top + row, left + col)
		end
		rows[#rows + 1] = (table.concat(cells):gsub("%s+$", ""))
	end

	return rows
end

local function find_row(rows, text)
	for _, row in ipairs(rows) do
		if row:find(text, 1, true) then
			return row
		end
	end
end

-- Hover markdown as ty sends it: bold names, inline code, and a heading.
local _, win = vim.lsp.util.open_floating_preview({
	"```python",
	"def classify(value: str) -> bool",
	"```",
	"---",
	"Return whether the value is present.",
	"",
	"## Arguments",
	"**some\\_value**: `dict[str, Any]`  ",
	"the value to check",
}, "markdown", { title = " Documentation ", max_width = 72 })
vim.cmd.redraw()
local rows
assert(vim.wait(3000, function()
	vim.cmd.redraw()
	rows = screen_rows(win)
	return find_row(rows, "Arguments") ~= nil and find_row(rows, "## Arguments") == nil
end, 20), "Hover heading still shows its # markers:\n" .. table.concat(rows, "\n"))

local argument = find_row(rows, "some_value")
assert(argument, "Hover lost the argument line:\n" .. table.concat(rows, "\n"))
assert(argument:match("^%s*some_value: dict%[str, Any%]$"), "Hover shows markdown markers: " .. vim.inspect(argument))

-- A focused popup keeps the cursor line rendered. CursorMoved, like
-- WinScrolled below, only fires from the main loop, so the test fires it.
vim.api.nvim_set_current_win(win)
for _, line in ipairs({ 7, 8 }) do
	vim.api.nvim_win_set_cursor(win, { line, 0 })
	vim.api.nvim_exec_autocmds("CursorMoved", { buffer = vim.api.nvim_win_get_buf(win) })
	vim.wait(200)
	vim.cmd.redraw()
	rows = screen_rows(win)
	assert(find_row(rows, "## Arguments") == nil, "The cursor line shows raw markdown:\n" .. table.concat(rows, "\n"))
	assert(
		find_row(rows, "some_value"):match("^%s*some_value: dict%[str, Any%]$"),
		"The cursor line shows raw markdown:\n" .. table.concat(rows, "\n")
	)
end
vim.cmd.wincmd("p")

local function floats()
	local wins = {}
	for _, w in ipairs(vim.api.nvim_list_wins()) do
		if vim.api.nvim_win_get_config(w).relative ~= "" then
			wins[#wins + 1] = w
		end
	end

	return wins
end

-- Every float except the popup is its scrollbar thumb.
local function thumb_of(popup)
	for _, w in ipairs(floats()) do
		if w ~= popup then
			return w, vim.api.nvim_win_get_config(w)
		end
	end
end

local float_count = #floats()
vim.api.nvim_win_close(win, true)
assert(float_count == 1, "A popup that fits got a scrollbar")

-- A popup taller than its window gets a thumb over the right border, at the
-- top, and the thumb moves to the bottom when the popup scrolls to the end.
local long = {}
for i = 1, 60 do
	long[#long + 1] = "Line " .. i .. " of the documentation."
end
local _, popup = vim.lsp.util.open_floating_preview(long, "markdown", { max_width = 72, max_height = 10 })
vim.cmd.redraw()
local thumb, config = thumb_of(popup)
assert(thumb, "An overflowing popup has no scrollbar")
assert(config.win == popup and config.col == vim.api.nvim_win_get_width(popup), "The thumb is not on the right border")
assert(config.row == 0 and config.height == 2, "The thumb at the top is wrong: " .. vim.inspect(config))
assert(vim.wo[thumb].winhighlight == "Normal:PmenuThumb", "The thumb is not drawn in PmenuThumb")

-- Neovim fires WinScrolled from its main loop while waiting for input, which a
-- script run with `-c` never reaches, so the test fires it after scrolling.
vim.api.nvim_win_call(popup, function()
	vim.cmd("normal! G")
end)
vim.api.nvim_exec_autocmds("WinScrolled", { pattern = tostring(popup) })
config = select(2, thumb_of(popup))
assert(config.row == 8 and config.height == 2, "The thumb did not follow the scroll: " .. vim.inspect(config))

vim.api.nvim_win_close(popup, true)
assert(#floats() == 0, "The thumb outlived its popup")

-- Markdown files keep `**` and backticks on screen so aligned tables line up.
local path = vim.fn.tempname() .. ".md"
vim.fn.writefile({ "**bold** and `code`" }, path)
vim.cmd.edit(path)
vim.cmd("RenderMarkdown buf_enable")
vim.cmd.redraw()
local file_row = screen_rows(0)[1]
vim.cmd("bwipeout!")
vim.fn.delete(path)
assert(file_row == "**bold** and `code`", "Markdown file hides its markers: " .. vim.inspect(file_row))

print("Hover checks passed: markers hidden in floats and kept in markdown files, scrollbar shown, moved, and closed")
