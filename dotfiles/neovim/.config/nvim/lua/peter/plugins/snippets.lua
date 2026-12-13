-- blink.cmp source for custom snippets. Bodies use LSP snippet syntax and expand with vim.snippet.
local M = {}

local SNIPPET_KIND = vim.lsp.protocol.CompletionItemKind.Snippet
local SNIPPET_FORMAT = vim.lsp.protocol.InsertTextFormat.Snippet

-- Filetypes that also get the snippets of other filetypes.
local EXTENDS = {
    NeogitCommitMessage = { "gitcommit" },
    markdown = { "gitcommit" },
}

-- Text that <leader>ix cut, for each buffer. vim.snippet always resolves $TM_SELECTED_TEXT to
-- empty, so snippets read this instead. It is kept until the insert session ends.
local selections = {}

local function escape(text)
    return (text:gsub("[\\$}]", "\\%0"))
end

local function build_snippets()
    local company = escape(vim.env.ATLASSIAN_COMPANY_NAME or "COMPANY_NAME")
    local project_keys = vim.split(vim.env.ATLASSIAN_PROJECT_KEY or "PROJECT_KEY", ",", { trimempty = true })

    local function refsx(prefix, project_key)
        local key = escape(project_key)
        return {
            prefix = prefix,
            body = string.format(
                "%s-${1:1234}: ${2:commit message}\n\nRefs: https://%s.atlassian.net/browse/%s-$1",
                key,
                company,
                key
            ),
        }
    end

    local gitcommit = {
        { prefix = "flake", body = "chore(nix): update `flake.lock`" },
        { prefix = "pack", body = "chore(nvim): update `nvim-pack-lock.json`" },
        {
            prefix = "refs",
            body = string.format("Refs: https://%s.atlassian.net/browse/%s-", company, escape(project_keys[1])),
        },
        refsx("refsx", project_keys[1]),
    }

    for i, key in ipairs(project_keys) do
        if i > 1 then
            table.insert(gitcommit, refsx("refs" .. i - 1, key))
            table.insert(gitcommit, refsx("refsx" .. i - 1, key))
        end
        table.insert(gitcommit, refsx(key, key))
        table.insert(gitcommit, refsx(string.lower(key), key))
    end

    return {
        javascript = {
            {
                prefix = "log",
                body = function(bufnr)
                    local lines = selections[bufnr] or {}
                    return "console.log(" .. escape(lines[1] or "") .. ")"
                end,
            },
        },
        gitcommit = gitcommit,
        go = {
            {
                prefix = "testfunc",
                body = table.concat({
                    "func Test${1:Foo}(t *testing.T) {",
                    "\tvar tests = []struct {",
                    "\t\tinput  string",
                    "\t\toutput string",
                    "\t}{",
                    "\t}",
                    "",
                    "\tfor _, tt := range tests {",
                    '\t\ttestname := fmt.Sprintf("%v,%v", tt.input, tt.output)',
                    "\t\tt.Run(testname, func(t *testing.T) {",
                    "\t\t\toutput := ${2:Bar}(tt.input)",
                    "\t\t\tif output != tt.output {",
                    '\t\t\t\tt.Errorf("got %v, expected %v", output, tt.output)',
                    "\t\t\t}",
                    "\t\t})",
                    "\t}",
                    "}",
                }, "\n"),
            },
        },
        yaml = {
            { prefix = "amd", body = "platform: linux/amd64" },
            { prefix = "arm", body = "platform: linux/arm64" },
        },
        conf = {
            { prefix = "ocb", body = "export OPENCODE_AGENT_BUILD_MODEL=" },
            { prefix = "ocp", body = "export OPENCODE_AGENT_PLAN_MODEL=" },
            { prefix = "upe", body = "export UV_PROJECT_ENVIRONMENT=.venv" },
        },
    }
end

local snippets

--- Cuts the visual selection, keeps it for the snippets, and starts insert mode.
function M.cut_selection()
    local mode = vim.fn.mode()
    local lines = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode })
    if mode == "V" and lines[1] then
        lines[1] = lines[1]:gsub("^%s+", "")
    end

    local bufnr = vim.api.nvim_get_current_buf()
    selections[bufnr] = lines
    vim.api.nvim_create_autocmd("InsertLeave", {
        buffer = bufnr,
        once = true,
        callback = function()
            selections[bufnr] = nil
        end,
    })
    vim.api.nvim_feedkeys('"_c', "n", false)
end

function M.new()
    return setmetatable({}, { __index = M })
end

function M:get_completions(ctx, callback)
    snippets = snippets or build_snippets()

    local filetype = vim.bo[ctx.bufnr].filetype
    local row = ctx.cursor[1] - 1
    local range = {
        start = { line = row, character = ctx.bounds.start_col - 1 },
        ["end"] = { line = row, character = ctx.cursor[2] },
    }

    local items = {}
    for _, ft in ipairs({ filetype, unpack(EXTENDS[filetype] or {}) }) do
        for _, snippet in ipairs(snippets[ft] or {}) do
            local body = type(snippet.body) == "function" and snippet.body(ctx.bufnr) or snippet.body
            table.insert(items, {
                label = snippet.prefix,
                kind = SNIPPET_KIND,
                insertTextFormat = SNIPPET_FORMAT,
                insertText = body,
                textEdit = { range = range, newText = body },
            })
        end
    end

    callback({
        items = items,
        is_incomplete_backward = false,
        is_incomplete_forward = false,
    })
end

-- Shows the expanded text in the documentation window, like the built-in snippets source.
function M:resolve(item, callback)
    local parsed = require("blink.cmp.sources.snippets.utils").safe_parse(item.insertText)
    local resolved = vim.deepcopy(item)
    resolved.detail = parsed and tostring(parsed) or item.insertText
    callback(resolved)
end

return M
