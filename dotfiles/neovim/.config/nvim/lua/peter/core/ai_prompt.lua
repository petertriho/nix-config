-- AI prompts and scratch notes share the files in `/tmp/ai-prompt/<date>/`. The
-- system cleans up /tmp, so there is no limit on the number of files.
--
-- Closing a code-bridge prompt or a note saves its text, also with `ZQ`. A
-- prompt or note is closed when no window shows it. `resume` lists the closed
-- ones.
local M = {}

local PRIVATE_DIR = tonumber("700", 8)

-- Resolve /tmp, because Neovim resolves symlinks in buffer names (on macOS
-- /tmp is /private/tmp).
M.root = vim.fn.resolve("/tmp") .. "/ai-prompt"

---@class peter.AiPrompt
---@field text string
---@field path? string nil for a prompt that the plugin still has in a buffer
---@field time? { sec: integer, nsec: integer }

function M.ensure_root()
    vim.fn.mkdir(M.root, "p", PRIVATE_DIR)
    -- `mkdir` does not change the mode of a directory that exists.
    vim.uv.fs_chmod(M.root, PRIVATE_DIR)
end

function M.new_path()
    M.ensure_root()
    local dir = M.root .. "/" .. os.date("%Y-%m-%d")
    vim.fn.mkdir(dir, "p", PRIVATE_DIR)
    return dir .. "/" .. ("%s-%08x.md"):format(os.date("%H%M%S"), vim.fn.rand())
end

function M.is_note(path)
    return path ~= "" and vim.startswith(vim.uv.fs_realpath(path) or vim.fn.resolve(path), M.root .. "/")
end

local function is_prompt(bufnr)
    return vim.api.nvim_buf_is_valid(bufnr) and vim.b[bufnr].is_code_bridge_buffer == true
end

local function find_prompt()
    return vim.iter(vim.api.nvim_list_bufs()):find(is_prompt)
end

local function find_note(path)
    return vim.iter(vim.api.nvim_list_bufs()):find(function(bufnr)
        return vim.api.nvim_buf_is_loaded(bufnr) and vim.api.nvim_buf_get_name(bufnr) == path
    end)
end

-- The plugin fills a new prompt with `@file` references only.
local function has_typed_text(lines)
    return vim.iter(table.concat(lines, "\n"):gmatch("%S+")):any(function(word)
        return not vim.startswith(word, "@")
    end)
end

local function save_prompt(bufnr)
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    if not has_typed_text(lines) then
        return
    end

    local ok, err = pcall(function()
        local path = vim.b[bufnr].ai_prompt_path or M.new_path()
        assert(vim.fn.writefile(lines, path) == 0, "cannot write " .. path)
    end)
    if not ok then
        vim.fn.setreg("+", table.concat(lines, "\n"))
        vim.notify("Failed to save the prompt, copied it to clipboard: " .. err, vim.log.levels.ERROR)
    end
end

local function save_note(bufnr)
    if not vim.bo[bufnr].modified then
        return
    end

    local ok, err = pcall(vim.api.nvim_buf_call, bufnr, function()
        vim.cmd("silent noautocmd write!")
    end)
    if not ok then
        vim.fn.setreg("+", table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), "\n"))
        vim.notify("Failed to save the note, copied it to clipboard: " .. err, vim.log.levels.ERROR)
    end
end

---@return peter.AiPrompt[] newest first, after the prompt that is in a buffer
local function list_closed()
    local prompts = {}
    local current = find_prompt()
    local current_path = current and vim.b[current].ai_prompt_path

    for _, path in ipairs(vim.fn.glob(M.root .. "/*/*.md", true, true)) do
        local note = find_note(path)
        local is_open = note and #vim.fn.win_findbuf(note) > 0
        local stat = vim.uv.fs_stat(path)
        if stat and path ~= current_path and not is_open then
            local ok, lines = pcall(vim.fn.readfile, path)
            local text = ok and table.concat(lines, "\n") or ""
            if text:find("%S") then
                table.insert(prompts, { text = text, path = path, time = stat.mtime })
            end
        end
    end
    table.sort(prompts, function(a, b)
        if a.time.sec ~= b.time.sec then
            return a.time.sec > b.time.sec
        end
        return a.time.nsec > b.time.nsec
    end)

    if current then
        local lines = vim.api.nvim_buf_get_lines(current, 0, -1, false)
        table.insert(prompts, 1, { text = table.concat(lines, "\n") })
    end
    return prompts
end

---@param prompt peter.AiPrompt
local function open_prompt(prompt)
    -- The plugin appends to a prompt that exists. Delete it, which saves its
    -- text, so that the new prompt has only the selected text.
    local current = find_prompt()
    if current then
        vim.api.nvim_buf_delete(current, { force = true })
    end

    -- A closed note can still have a hidden buffer, which would become stale.
    local note = find_note(prompt.path)
    if note then
        save_note(note)
        vim.api.nvim_buf_delete(note, { force = true })
    end

    -- The plugin opens no prompt from a buffer that has no name, so run the
    -- command in a named scratch buffer.
    local scratch = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_name(scratch, "code-bridge-resume-" .. scratch)
    local ok, err = pcall(vim.api.nvim_buf_call, scratch, function()
        vim.cmd("CodeBridgeTmuxInteractive")
    end)
    vim.api.nvim_buf_delete(scratch, { force = true })
    if not ok then
        error(err, 0)
    end

    local bufnr = assert(find_prompt(), "the prompt did not open")
    local lines = vim.split(prompt.text, "\n")
    vim.b[bufnr].ai_prompt_path = prompt.path

    -- Without an undo entry, `u` cannot replace the text with the context of
    -- the scratch buffer.
    local undolevels = vim.bo[bufnr].undolevels
    vim.bo[bufnr].undolevels = -1
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
    vim.bo[bufnr].undolevels = undolevels

    -- `nvim_buf_call` restores the previous window.
    local win = vim.fn.bufwinid(bufnr)
    vim.api.nvim_set_current_win(win)
    vim.api.nvim_win_set_cursor(win, { #lines, #lines[#lines] })
end

---@param prompt peter.AiPrompt
local function reopen(prompt)
    if not prompt.path then
        vim.cmd("CodeBridgeResumePrompt")
        return
    end

    local ok, err = pcall(open_prompt, prompt)
    if not ok then
        vim.notify("Failed to reopen " .. prompt.path .. ": " .. err, vim.log.levels.ERROR)
    end
end

---@param prompts peter.AiPrompt[]
local function pick(prompts)
    require("snacks").picker({
        title = "Prompt History",
        items = vim.tbl_map(function(prompt)
            return { text = prompt.text, prompt = prompt, preview = { text = prompt.text, ft = "markdown" } }
        end, prompts),
        preview = "preview",
        format = function(item)
            local time = item.prompt.time
            local label = time and os.date("%b %d %H:%M", time.sec) or "hidden"
            return {
                { ("%-14s"):format(label), time and "Comment" or "Special" },
                { vim.trim((item.text:gsub("%s+", " "))) },
            }
        end,
        confirm = function(picker, item)
            picker:close()
            if item then
                -- The picker restores the focus when it closes.
                vim.schedule(function()
                    reopen(item.prompt)
                end)
            end
        end,
    })
end

-- Reopen a closed prompt or note in the code-bridge prompt. Show a menu if
-- there is more than one.
function M.resume()
    local prompts = list_closed()
    if #prompts == 0 then
        vim.notify("No prompt to resume")
    elseif #prompts == 1 then
        reopen(prompts[1])
    else
        pick(prompts)
    end
end

function M.setup()
    local group = vim.api.nvim_create_augroup("_ai_prompt", { clear = true })

    -- `bufhidden = "hide"` on the prompt is not sufficient, because `ZQ`, `:q!`
    -- and `:bd` still unload the buffer. `BufUnload` runs before the text is
    -- freed for every way to close the prompt.
    vim.api.nvim_create_autocmd("BufUnload", {
        group = group,
        callback = function(args)
            if is_prompt(args.buf) then
                save_prompt(args.buf)
            end
        end,
    })

    vim.api.nvim_create_autocmd("BufWinLeave", {
        group = group,
        callback = function(args)
            if M.is_note(vim.api.nvim_buf_get_name(args.buf)) then
                save_note(args.buf)
            end
        end,
    })
end

return M
