local keymap = vim.keymap.set
local opts = { noremap = true, silent = true }
local multicursor_ns = vim.api.nvim_create_namespace("nvim.multicursor")

-- Buffers: Navigation
keymap("n", "<C-n>", "<CMD>bnext<CR>", { desc = "Next Buffer" })
keymap("n", "<C-p>", "<CMD>bprev<CR>", { desc = "Previous Buffer" })
keymap("n", "<S-l>", "<CMD>bnext<CR>", { desc = "Next Buffer" })
keymap("n", "<S-h>", "<CMD>bprev<CR>", { desc = "Previous Buffer" })
keymap("n", "<S-m>", "<C-^>", { desc = "Alternate Buffer" })

-- Buffers: go to the nearest jumplist entry in another buffer, then to the last cursor position there.
local function jump_buffer(direction)
    local jumps, index = unpack(vim.fn.getjumplist())
    local current = vim.api.nvim_get_current_buf()
    local from = index + 1
    local to = from + direction
    while jumps[to] and (jumps[to].bufnr == current or not vim.api.nvim_buf_is_valid(jumps[to].bufnr)) do
        to = to + direction
    end
    if not jumps[to] then
        return
    end
    -- Go forward to the last entry of the run in that buffer, so that the
    -- jumplist position matches a backward jump to the same buffer.
    while direction > 0 and jumps[to + 1] and jumps[to + 1].bufnr == jumps[to].bufnr do
        to = to + 1
    end
    vim.cmd("normal! " .. math.abs(to - from) .. vim.keycode(direction > 0 and "<C-i>" or "<C-o>"))
    vim.cmd([[normal! g`"zz]])
end
keymap("n", "<C-M-o>", function()
    jump_buffer(-1)
end, { desc = "Previous Buffer in Jumplist" })
keymap("n", "<C-M-i>", function()
    jump_buffer(1)
end, { desc = "Next Buffer in Jumplist" })

-- Windows: Navigation
keymap("n", "<C-j>", "<C-w>j", {})
keymap("n", "<C-k>", "<C-w>k", {})
keymap("n", "<C-h>", "<C-w>h", {})
keymap("n", "<C-l>", "<C-w>l", {})
keymap("n", "<C-\\>", "<C-w>p", {})

-- Exchange lines
keymap("n", "]e", ":m .+1<CR>==", { unpack(opts), desc = "Exchange Below" })
keymap("n", "[e", ":m .-2<CR>==", { unpack(opts), desc = "Exchange Above" })
keymap("x", "]e", ":m '>+1<CR>gv=gv", { unpack(opts), desc = "Exchange Below" })
keymap("x", "[e", ":m '<-2<CR>gv=gv", { unpack(opts), desc = "Exchange Above" })

-- Diagnostics: next/prev
keymap("n", "]d", function()
    vim.diagnostic.jump({ count = 1, float = true })
end, { desc = "Next Diagnostic" })
keymap("n", "[d", function()
    vim.diagnostic.jump({ count = -1, float = true })
end, { desc = "Prev Diagnostic" })

-- Search: In Visual Selection (gV avoids shadowing built-in gv reselect)
keymap("x", "gV", [[<Esc>/\%V]], { unpack(opts), desc = "Search in visual selection" })

-- ESC to turn off hlsearch
keymap("n", "<ESC>", function()
    vim.cmd.nohlsearch()
    vim.cmd.diffupdate()
    vim.api.nvim_buf_clear_namespace(0, multicursor_ns, 0, -1)
    pcall(require("snacks").notifier.hide)
    -- If the plugin is not loaded, no rows exist, so this does not load it.
    local progress = package.loaded["progress"]
    if progress then
        progress.hide()
    end
end, {
    desc = "Clear",
})

-- Terminal
keymap("t", "<C-q>", "<C-\\><C-n>", { desc = "Exit terminal mode" })

-- Readline keys in Insert and Command-line mode. At the end of the line, <C-d>, <C-e> and <C-f>
-- keep their Vim meaning, and <C-x><C-a> gives the Vim meaning of <C-a>.
local function at_line_end()
    return vim.fn.col(".") > #vim.api.nvim_get_current_line()
end
local function at_cmdline_end()
    return vim.fn.getcmdpos() > #vim.fn.getcmdline()
end
keymap("i", "<C-a>", "<C-o>^", { desc = "Go to First Non-Blank" })
keymap("c", "<C-a>", "<Home>", { desc = "Go to Line Start" })
keymap("i", "<C-x><C-a>", "<C-a>", { desc = "Insert Last Inserted Text" })
keymap("c", "<C-x><C-a>", "<C-a>", { desc = "Insert All Matches" })
keymap("i", "<C-b>", function()
    return vim.api.nvim_get_current_line():find("^%s*$") and at_line_end() and "0<C-d><Esc>kJA" or "<Left>"
end, { expr = true, desc = "Move Left, or Join Blank Line to Line Above" })
keymap("c", "<C-b>", "<Left>", { desc = "Move Left" })
keymap("i", "<C-d>", function()
    return at_line_end() and "<C-d>" or "<Del>"
end, { expr = true, desc = "Delete Char, or Dedent at Line End" })
keymap("c", "<C-d>", function()
    return at_cmdline_end() and "<C-d>" or "<Del>"
end, { expr = true, desc = "Delete Char, or List Matches at Line End" })
keymap("i", "<C-e>", function()
    return (at_line_end() or vim.fn.pumvisible() == 1) and "<C-e>" or "<End>"
end, { expr = true, desc = "Go to Line End, Close Menu, or Insert Char Below at Line End" })
keymap("i", "<C-f>", function()
    return at_line_end() and "<C-f>" or "<Right>"
end, { expr = true, desc = "Move Right, or Re-indent at Line End" })
keymap("c", "<C-f>", function()
    return at_cmdline_end() and vim.o.cedit or "<Right>"
end, { expr = true, desc = "Move Right, or Open Command-line Window at Line End" })
keymap("c", "<C-t>", function()
    if vim.fn.getcmdtype():find("[/?]") then
        return "<C-t>"
    end
    local line, pos, move = vim.fn.getcmdline(), vim.fn.getcmdpos(), ""
    -- <BS> on an empty command line leaves Command-line mode.
    if vim.fn.strchars(line) < 2 then
        return ""
    end
    if pos > #line then
        move, pos = "<Left>", pos - 1
    elseif pos <= 1 then
        move, pos = "<Right>", pos + 1
    end
    -- Delete the character before the cursor, and insert it again after the next character.
    return vim.keycode(move .. "<BS><Right>") .. vim.fn.matchstr(line:sub(1, pos - 1), ".$")
end, { expr = true, replace_keycodes = false, desc = "Swap Chars, or Previous Match in Search" })
keymap("c", "<C-u>", function()
    local pos = vim.fn.getcmdpos()
    if pos > 1 then
        vim.fn.setreg("-", vim.fn.getcmdline():sub(1, pos - 1))
    end
    return "<C-u>"
end, { expr = true, desc = 'Delete to Line Start into "- Register' })
keymap("c", "<C-y>", function()
    return vim.fn.pumvisible() == 1 and "<C-y>" or "<C-r>-"
end, { expr = true, desc = 'Put "- Register, or Accept Menu Item' })

-- Incremental Selection
vim.keymap.set("x", "<CR>", function()
    if vim.treesitter.get_parser(nil, nil, { error = false }) then
        vim.treesitter.select("parent", vim.v.count1)
    else
        vim.lsp.buf.selection_range(vim.v.count1)
    end
end, { desc = "Select parent (outer) node" })

vim.keymap.set("x", "<BS>", function()
    if vim.treesitter.get_parser(nil, nil, { error = false }) then
        vim.treesitter.select("child", vim.v.count1)
    else
        vim.lsp.buf.selection_range(-vim.v.count1)
    end
end, { desc = "Select child (inner) node" })

-- Leader (mapleader/maplocalleader already set in core/init.lua before requires)

keymap("", "<leader><leader>", "<CMD>update<CR>", { desc = "Update" })
keymap("", "<leader>-", "<C-w>s", { desc = "Split Below" })
keymap("", "<leader>\\", "<C-w>v", { desc = "Split Right" })

keymap("n", "<leader>/", "gcc", { desc = "Comment", remap = true })
keymap("v", "<leader>/", "gc", { desc = "Comment", remap = true })

-- Quickfix
local function qf_navigate(direction)
    local qf_list = vim.fn.getqflist()
    if #qf_list == 0 then
        return
    end
    local current = vim.fn.getqflist({ idx = 0 }).idx

    local commands = {
        next = current == #qf_list and "cfirst" or "cnext",
        prev = current == 1 and "clast" or "cprev",
    }
    vim.cmd(commands[direction])
end

keymap("", "qn", function()
    qf_navigate("next")
end, { unpack(opts), desc = "QF Next" })
keymap("", "qp", function()
    qf_navigate("prev")
end, { unpack(opts), desc = "QF Prev" })

keymap("", "q<CR>", function()
    vim.fn.setqflist({}, "a", {
        items = {
            {
                bufnr = vim.api.nvim_get_current_buf(),
                lnum = vim.api.nvim_win_get_cursor(0)[1],
                text = vim.api.nvim_get_current_line(),
            },
        },
    })
end, { unpack(opts), desc = "QF Add" })

-- Register
keymap({ "n", "v" }, "<leader>y", [["+y]], { desc = "Yank+" })
keymap("n", "<leader>Y", [["+Y]], { unpack(opts), desc = "Yank+ EOL" })
keymap({ "n", "v" }, "<leader>p", [["+p]], { desc = "Put+" })
keymap({ "n", "v" }, "<leader>P", [["+P]], { desc = "Put+ Before" })
keymap({ "n", "v" }, "<leader>x", [["_d]], { desc = "Delete_" })
keymap({ "n", "v" }, "<leader>X", [["+d]], { desc = "Delete+" })

keymap("n", "<leader>ig", [["+gp]], { desc = "gput+" })
keymap("n", "<leader>iG", [["+gP]], { desc = "gPut+" })

keymap("n", "<leader>iy", "<CMD>%y+<CR>", { desc = "Yank File" })
keymap("n", "<leader>ip", function()
    vim.cmd("keepjumps silent %delete _")
    vim.cmd("0put +")
    vim.cmd("silent $delete _")
end, { desc = "Put File" })

-- AI prompt scratch files
-- Resolve /tmp so the root matches nvim's symlink-resolved buffer names
-- (on macOS /tmp -> /private/tmp), keeping the exclusion check below working.
local ai_prompt_root = vim.fn.resolve("/tmp") .. "/ai-prompt"

local function ensure_ai_prompt_root()
    vim.fn.mkdir(ai_prompt_root, "p")
end

local function ai_prompt_today_dir()
    return ai_prompt_root .. "/" .. os.date("%Y-%m-%d")
end

local function open_ai_prompt_split(path)
    vim.cmd("split " .. vim.fn.fnameescape(path))
end

local function new_ai_prompt_path(dir)
    return dir .. "/" .. ("%s-%08x.md"):format(os.date("%H%M%S"), vim.fn.rand())
end

keymap("n", "<leader>an", function()
    local dir = ai_prompt_today_dir()
    vim.fn.mkdir(dir, "p")

    local path = new_ai_prompt_path(dir)
    if vim.fn.writefile({}, path) ~= 0 then
        vim.notify("Failed to create " .. path, vim.log.levels.ERROR)
        return
    end

    vim.g.ai_prompt_last_file = path
    open_ai_prompt_split(path)
end, { desc = "AI Prompt New" })

keymap("n", "<leader>aN", function()
    if not vim.g.ai_prompt_last_file then
        vim.notify("No AI prompt scratch file in this session", vim.log.levels.WARN)
        return
    end

    open_ai_prompt_split(vim.g.ai_prompt_last_file)
end, { desc = "AI Prompt Previous" })

keymap("n", "<leader>af", function()
    ensure_ai_prompt_root()
    require("snacks").picker.files({ cwd = ai_prompt_root, confirm = "edit_split" })
end, { desc = "AI Prompt Files" })

keymap("n", "<leader>ag", function()
    ensure_ai_prompt_root()
    require("snacks").picker.grep({ cwd = ai_prompt_root, confirm = "edit_split" })
end, { desc = "AI Prompt Grep" })

-- Copy @-prefixed paths (for AI / sharing)
keymap("n", "<leader>ap", function()
    local paths = {}
    for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
        if vim.bo[bufnr].buflisted and vim.bo[bufnr].buftype == "" and vim.api.nvim_buf_is_loaded(bufnr) then
            local name = vim.api.nvim_buf_get_name(bufnr)
            if name ~= "" then
                local resolved = vim.uv.fs_realpath(name) or vim.fn.resolve(name)
                if not vim.startswith(resolved, ai_prompt_root .. "/") then
                    local rel = vim.fn.fnamemodify(name, ":.")
                    table.insert(paths, "@" .. rel)
                end
            end
        end
    end
    local result = table.concat(paths, "\n")
    vim.fn.setreg("+", result)
    vim.notify("Copied: " .. #paths .. " buffer path(s)")
end, { desc = "@all" })

keymap("n", "<leader>ab", function()
    local path = vim.fn.expand("%:.")
    vim.fn.setreg("+", "@" .. path)
    vim.notify("Copied: @" .. path)
end, { desc = "@buffer" })

keymap("x", "<leader>av", function()
    local path = vim.fn.expand("%:.")
    -- `'<`/`'>` are only set when visual mode is left, so read the live
    -- selection endpoints instead: `v` is the anchor, `.` is the cursor.
    local anchor = vim.fn.line("v")
    local cursor = vim.fn.line(".")
    local start_line = math.min(anchor, cursor)
    local end_line = math.max(anchor, cursor)
    local result = "@" .. path .. "#L" .. start_line .. "-" .. end_line
    vim.fn.setreg("+", result)
    vim.notify("Copied: " .. result)
end, { desc = "@buffer#L1-2" })

-- Send current buffer text to an agent pane in the current tmux session.
keymap("n", "<leader>as", function()
    local processes = { "claude", "opencode", "pi" }
    local bufnr = vim.api.nvim_get_current_buf()
    local buffer_path = vim.api.nvim_buf_get_name(bufnr)
    local is_ai_prompt_buffer = buffer_path ~= "" and vim.startswith(vim.fn.resolve(buffer_path), ai_prompt_root .. "/")
    local content = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")

    if content == "" then
        vim.notify("Current buffer is empty", vim.log.levels.WARN)
        return
    end

    local target, target_error = require("peter.core.tmux").find_pane(processes, "-s")
    if target_error then
        vim.fn.setreg("+", content)
        vim.notify(target_error .. ", copied buffer to clipboard", vim.log.levels.WARN)
        return
    end

    if not target then
        vim.fn.setreg("+", content)
        vim.notify(
            "No tmux pane found running " .. table.concat(processes, "/") .. ", copied buffer to clipboard",
            vim.log.levels.WARN
        )
        return
    end

    local temp_file = vim.fn.tempname()
    local file = io.open(temp_file, "wb")
    if not file then
        vim.fn.setreg("+", content)
        vim.notify("Failed to create temp file, copied buffer to clipboard", vim.log.levels.ERROR)
        return
    end

    file:write(content)
    file:close()

    local buffer_name = "nvim-agent-send-" .. vim.fn.getpid()
    local load = vim.system({ "tmux", "load-buffer", "-b", buffer_name, temp_file }):wait()
    vim.fn.delete(temp_file)
    if load.code ~= 0 then
        vim.fn.setreg("+", content)
        vim.notify("Failed to load tmux buffer, copied buffer to clipboard", vim.log.levels.ERROR)
        return
    end

    local paste = vim.system({ "tmux", "paste-buffer", "-b", buffer_name, "-p", "-t", target }):wait()
    local paste_failed = paste.code ~= 0
    vim.system({ "tmux", "delete-buffer", "-b", buffer_name }):wait()

    if paste_failed then
        vim.fn.setreg("+", content)
        vim.notify("Failed to send buffer to " .. target .. ", copied buffer to clipboard", vim.log.levels.ERROR)
        return
    end

    if is_ai_prompt_buffer then
        local saved = pcall(vim.cmd.write)
        if not saved then
            vim.notify("Sent buffer to " .. target .. " but failed to save prompt file", vim.log.levels.WARN)
        elseif vim.fn.winnr("$") > 1 then
            vim.cmd.close()
        else
            vim.cmd.bdelete()
        end
    end

    local window_id
    local panes = vim.system({ "tmux", "list-panes", "-s", "-F", "#{pane_id} #{window_id}" }, { text = true }):wait()
    if panes.code == 0 then
        for line in panes.stdout:gmatch("[^\n]+") do
            local pane_id, pane_window_id = line:match("^(%S+)%s+(%S+)$")
            if pane_id == target then
                window_id = pane_window_id
                break
            end
        end
    end

    local switch_failed = false
    if window_id then
        switch_failed = vim.system({ "tmux", "select-window", "-t", window_id }):wait().code ~= 0
    end

    local select_pane = vim.system({ "tmux", "select-pane", "-t", target }):wait()
    switch_failed = switch_failed or select_pane.code ~= 0

    if switch_failed then
        vim.notify("Sent buffer to " .. target .. " but failed to switch pane", vim.log.levels.WARN)
    end
end, { desc = "Send Buffer to Agent" })

-- Diagnostics
keymap("n", "<leader>cx", function()
    vim.diagnostic.setqflist()
end, { desc = "Diagnostics QF" })
keymap("n", "<leader>cX", function()
    vim.diagnostic.setqflist({ bufnr = 0 })
end, { desc = "Buffer Diagnostics QF" })
keymap("n", "<leader>cl", function()
    vim.diagnostic.setloclist()
end, { desc = "Diagnostics Loclist" })

-- Insert helpers
keymap("", "<leader>ic", ":!<Up><CR>", { desc = "Last Command" })
keymap("", "<leader>ie", ":!chmod +x %<CR>", { desc = "Executable" })

-- Indentation: `-indentonly` leaves whitespace after the indent unchanged.
keymap("n", "<leader>us", "<CMD>retab! -indentonly<CR>", { desc = "Standardize Tabs" })
keymap("n", "<leader>uS", "<CMD>setlocal et | retab -indentonly<CR>", { desc = "Tabs 󰜴 Spaces" })
keymap("n", "<leader>uT", "<CMD>setlocal noet | retab! -indentonly<CR>", { desc = "Spaces 󰜴 Tabs" })

-- The indent that 'indentexpr' or 'cindent' gives the cursor line, or -1 if neither is set.
local function expected_indent()
    if vim.bo.indentexpr == "" then
        return vim.bo.cindent and vim.fn.cindent(".") or -1
    end
    -- An 'indentexpr' can move the cursor. Outside an expr mapping, such as
    -- in a blink.cmp fallback, Neovim does not restore it.
    local view = vim.fn.winsaveview()
    vim.v.lnum = vim.fn.line(".")
    local ok, indent = pcall(vim.api.nvim_eval, vim.bo.indentexpr)
    vim.fn.winrestview(view)
    return ok and tonumber(indent) or -1
end

-- On a blank line below the expected indent, <Tab> re-indents the line. Otherwise it does
-- what the default <Tab> does: it jumps in an active snippet, or it inserts a tab.
keymap("i", "<Tab>", function()
    if vim.snippet.active({ direction = 1 }) then
        return "<Cmd>lua vim.snippet.jump(1)<CR>"
    end
    -- <C-f> re-indents only when 'indentkeys' (or 'cinkeys' for 'cindent') contains "!^F".
    local keys = vim.bo.indentexpr ~= "" and vim.bo.indentkeys or vim.bo.cinkeys
    if
        vim.api.nvim_get_current_line():find("^%s*$")
        and keys:find("!^F", 1, true)
        and vim.fn.indent(".") < expected_indent()
    then
        return "<C-f>"
    end
    return "<Tab>"
end, { expr = true, desc = "Indent Blank Line" })

-- Underline the indent from its first tab ('expandtab') or first space ('noexpandtab').
local function indent_hl()
    if vim.w.indent_hl then
        -- The match is already gone if a plugin called clearmatches().
        pcall(vim.fn.matchdelete, vim.w.indent_hl)
        vim.w.indent_hl = nil
    end
    if vim.g.indent_hl and vim.bo.buftype == "" then
        local pattern = vim.bo.expandtab and [[^ *\zs\t\s*]] or [[^\t*\zs \s*]]
        vim.w.indent_hl = vim.fn.matchadd("DiagnosticUnderlineHint", pattern)
    end
end
local indent_hl_group = vim.api.nvim_create_augroup("_indent_hl", { clear = true })
vim.api.nvim_create_autocmd({ "BufWinEnter", "WinEnter" }, { group = indent_hl_group, callback = indent_hl })
vim.api.nvim_create_autocmd("OptionSet", { group = indent_hl_group, pattern = "expandtab", callback = indent_hl })
keymap("n", "<leader>ut", function()
    vim.g.indent_hl = not vim.g.indent_hl
    for _, win in ipairs(vim.api.nvim_list_wins()) do
        vim.api.nvim_win_call(win, indent_hl)
    end
end, { desc = "Highlight Mixed Indent" })

-- Tools
keymap("n", "<leader>tu", function()
    if not vim.g.loaded_undotree_plugin then
        vim.cmd.packadd("nvim.undotree")
    end
    require("undotree").open()
end, { desc = "Undotree" })

-- Leaf reads the saved file, and `-w` reloads it after each write.
keymap("n", "<leader>tm", function()
    local path = vim.api.nvim_buf_get_name(0)
    if vim.bo.buftype ~= "" or path == "" or not vim.uv.fs_stat(path) then
        vim.notify("Leaf: buffer has no file on disk", vim.log.levels.WARN)
        return
    end
    require("snacks").terminal.toggle({ "leaf", "-w", path }, { win = { position = "right" } })
end, { desc = "Leaf Preview" })
