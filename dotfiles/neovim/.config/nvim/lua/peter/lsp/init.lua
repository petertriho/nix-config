local M = {}

-- Languages where ctags-lsp should be completely filtered out
local CTAGS_FILTER_LANGUAGES = { "python", "typescript", "javascript" }

local function should_filter_ctags(bufnr)
    local filetype = vim.bo[bufnr].filetype
    return vim.tbl_contains(CTAGS_FILTER_LANGUAGES, filetype)
end

-- An empty Location[] means "no results" and must fall through to ctags fallback.
-- A non-list table is a single Location/LocationLink and counts as one result.
local function result_has_items(result)
    if result == nil then
        return false
    end
    if vim.islist(result) then
        return #result > 0
    end
    return true
end

local function read_line(filename, lnum)
    if vim.fn.bufloaded(filename) == 1 then
        return vim.api.nvim_buf_get_lines(vim.fn.bufadd(filename), lnum - 1, lnum, false)[1]
    end
    -- Some targets, such as namespace packages, are directories and cannot be read.
    local ok, lines = pcall(vim.fn.readfile, filename, "", lnum)
    return ok and lines[lnum] or nil
end

local PYREFLY_CALL_DUNDERS = { __init__ = true, __new__ = true, __call__ = true }

local function is_call_dunder(item)
    local line = read_line(item.filename, item.lnum)
    return line ~= nil and PYREFLY_CALL_DUNDERS[line:match("def%s+([%w_]+)")] == true
end

-- pyrefly resolves a call through `__init__`, `__new__`, or `__call__`, and no setting turns this
-- off. `typeDefinition` also reports the class, so `gd` and `grd` can still reach it.
-- The position is captured here because the cursor can move before the results arrive.
local function make_pyrefly_constructor_resolver()
    local bufnr = vim.api.nvim_get_current_buf()
    local client = vim.lsp.get_clients({ bufnr = bufnr, name = "pyrefly" })[1]
    if not client then
        return nil
    end

    local name = vim.fn.expand("<cword>")
    local params = vim.lsp.util.make_position_params(0, client.offset_encoding)

    return function(items, show_items)
        if not vim.iter(items):any(is_call_dunder) then
            show_items(items)
            return
        end

        client:request(vim.lsp.protocol.Methods.textDocument_typeDefinition, params, function(err, result)
            -- A constructor also reports its parameter types, so match the class by name.
            local locations = not err and result and (vim.islist(result) and result or { result }) or {}
            for _, location in ipairs(locations) do
                local filename = vim.uri.to_fname(location.uri or location.targetUri)
                local range = location.range or location.targetRange
                local lnum = range.start.line + 1
                local line = read_line(filename, lnum)
                if line and line:match("^%s*class%s+" .. vim.pesc(name) .. "%f[^%w_]") then
                    show_items({ { filename = filename, lnum = lnum, col = range.start.character + 1, text = "" } })
                    return
                end
            end
            show_items(items)
        end, bufnr)
    end
end

-- Helper function to make LSP requests with client tracking
local function make_lsp_request(method, make_params_fn, resolve_items)
    local bufnr = vim.api.nvim_get_current_buf()
    local filter_ctags = should_filter_ctags(bufnr)

    local all_clients = vim.lsp.get_clients({ bufnr = bufnr, method = method })
    if #all_clients == 0 then
        vim.notify("No LSP clients support " .. method, vim.log.levels.WARN)
        return
    end

    -- Separate ctags from regular clients
    local regular_clients = {}
    local ctags_client = nil

    for _, client in ipairs(all_clients) do
        if client.name == "ctags_lsp" then
            ctags_client = client
        else
            table.insert(regular_clients, client)
        end
    end

    -- Phase 1: Request from regular LSP clients first
    local responses = {}
    local pending = #regular_clients

    -- If no regular clients, go straight to ctags
    if pending == 0 and ctags_client then
        regular_clients = { ctags_client }
        ctags_client = nil
        pending = 1
    end

    local function process_results()
        local seen = {}
        local regular = {}
        local ctags = {}

        for client_id, response in pairs(responses) do
            local client = response.client
            local is_ctags = client.name == "ctags_lsp"
            local result = response.result

            local items = result
            -- Handle both single location and array of locations
            if not vim.islist(items) then
                items = { items }
            end

            for _, item in ipairs(items) do
                local location = item.targetUri and item or item
                local uri = location.uri or location.targetUri
                local range = location.range or location.targetRange

                if uri and range then
                    local filename = vim.uri.to_fname(uri)
                    local lnum = range.start.line + 1
                    local key = string.format("%s:%d", filename, lnum)

                    if not seen[key] then
                        seen[key] = true
                        local qf_item = {
                            filename = filename,
                            lnum = lnum,
                            col = range.start.character + 1,
                            text = item.text or "",
                        }

                        if is_ctags then
                            table.insert(ctags, qf_item)
                        else
                            table.insert(regular, qf_item)
                        end
                    end
                end
            end
        end

        local final_items
        -- ctags as fallback
        if filter_ctags and #regular == 0 and #ctags > 0 then
            final_items = ctags
        else
            -- put ctags at the end
            if not filter_ctags then
                vim.list_extend(regular, ctags)
            end
            final_items = regular
        end

        local function show_items(items)
            vim.fn.setqflist({}, " ", { items = items, title = method })
            if #items > 1 then
                vim.cmd("botright copen")
            elseif #items == 1 then
                vim.cmd.cfirst()
            end
        end

        if resolve_items then
            resolve_items(final_items, show_items)
        else
            show_items(final_items)
        end
    end

    -- Zero regular clients and no ctags fallback: nothing to request, still update UI.
    if pending == 0 then
        process_results()
        return
    end

    for _, client in ipairs(regular_clients) do
        local params = make_params_fn and make_params_fn(client)
            or vim.lsp.util.make_position_params(0, client.offset_encoding)

        client:request(method, params, function(err, result)
            -- Count items, not just nil: an empty list must fall through to ctags fallback.
            if not err and result_has_items(result) then
                responses[client.id] = { result = result, client = client }
            end

            pending = pending - 1

            -- Phase 2: If regular LSP returned nothing and we need ctags as fallback
            if pending == 0 then
                -- Check if we got any regular results
                local has_regular_results = false
                for _, response in pairs(responses) do
                    if response.client.name ~= "ctags_lsp" then
                        has_regular_results = true
                        break
                    end
                end

                -- Request ctags only if needed
                local should_request_ctags = ctags_client
                    and ((filter_ctags and not has_regular_results) or not filter_ctags)

                if should_request_ctags then
                    pending = 1
                    local params = make_params_fn and make_params_fn(ctags_client)
                        or vim.lsp.util.make_position_params(0, ctags_client.offset_encoding)

                    ctags_client:request(method, params, function(err, result)
                        if not err and result_has_items(result) then
                            responses[ctags_client.id] = { result = result, client = ctags_client }
                        end

                        pending = pending - 1
                        if pending == 0 then
                            process_results()
                        end
                    end)
                else
                    process_results()
                end
            end
        end)
    end
end

local methods = vim.lsp.protocol.Methods

local LSP_METHODS = {
    [methods.textDocument_codeAction] = {
        keymaps = {
            {
                { "n", "x" },
                "gra",
                function()
                    vim.lsp.buf.code_action()
                end,
                { desc = "Code Actions" },
            },
            {
                { "n", "x" },
                "grA",
                function()
                    vim.lsp.buf.code_action({ context = { only = { "source", "refactor", "quickfix" } } })
                end,
                { desc = "Code Actions (ALL)" },
            },
        },
    },
    [methods.textDocument_declaration] = {
        keymaps = {
            {
                "n",
                "grd",
                function()
                    make_lsp_request(methods.textDocument_declaration, nil, make_pyrefly_constructor_resolver())
                end,
                { desc = "Declaration" },
            },
        },
    },
    [methods.textDocument_definition] = {
        keymaps = {
            {
                "n",
                "gd",
                function()
                    make_lsp_request(methods.textDocument_definition, nil, make_pyrefly_constructor_resolver())
                end,
                { desc = "Definition" },
            },
        },
    },
    [methods.textDocument_documentSymbol] = {
        callback = function(client, bufnr)
            if vim.b[bufnr].lsp_document_symbols then
                return
            end
            require("nvim-navic").attach(client, bufnr)
            vim.b[bufnr].lsp_document_symbols = true
        end,
    },
    [methods.textDocument_hover] = {
        keymaps = {
            {
                "n",
                "K",
                function()
                    vim.lsp.buf.hover({ border = "rounded" })
                end,
                { desc = "Hover" },
            },
        },
    },
    [methods.textDocument_implementation] = {
        keymaps = {
            {
                "n",
                "gri",
                function()
                    make_lsp_request(methods.textDocument_implementation)
                end,
                { desc = "Implementation" },
            },
        },
    },
    [methods.textDocument_inlineCompletion] = {
        callback = function(client, bufnr)
            pcall(vim.lsp.inline_completion.enable, true, { bufnr = bufnr })
        end,
    },
    [methods.textDocument_onTypeFormatting] = {
        callback = function(client, bufnr)
            vim.lsp.on_type_formatting.enable(true, {
                client_id = client.id,
            })
        end,
    },
    [methods.textDocument_rename] = {
        keymaps = {
            {
                "n",
                "grn",
                function()
                    vim.lsp.buf.rename()
                end,
                { desc = "Rename" },
            },
        },
    },
    [methods.textDocument_references] = {
        keymaps = {
            {
                "n",
                "grr",
                function()
                    make_lsp_request(methods.textDocument_references, function(client)
                        local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
                        params.context = { includeDeclaration = true }
                        return params
                    end)
                end,
                { desc = "References" },
            },
        },
    },
    [methods.textDocument_signatureHelp] = {
        keymaps = {
            {
                { "n", "i" },
                "<C-s>",
                function()
                    vim.lsp.buf.signature_help({ border = "rounded" })
                end,
                { desc = "Signature Help" },
            },
        },
    },
    [methods.textDocument_typeDefinition] = {
        keymaps = {
            {
                "n",
                "grt",
                function()
                    make_lsp_request(methods.textDocument_typeDefinition)
                end,
                { desc = "Type Definition" },
            },
        },
    },
}

local function create_buf_keymap(bufnr)
    local function buf_keymap(mode, lhs, rhs, opts)
        opts = opts or {}
        opts.buffer = bufnr
        vim.keymap.set(mode, lhs, rhs, opts)
    end
    return buf_keymap
end

local function lsp_setup_method(client, bufnr, method)
    local config = LSP_METHODS[method]

    if not config then
        return
    end

    if config.keymaps then
        local buf_keymap = create_buf_keymap(bufnr)
        for _, keymap in ipairs(config.keymaps) do
            buf_keymap(unpack(keymap))
        end
    end

    if config.callback then
        config.callback(client, bufnr)
    end
end

local function translate_diagnostic_message(message, code)
    -- If we have a code, prepend it to the message for parsing
    local message_with_code = code and ("TS" .. tostring(code) .. ": " .. message) or message
    local parsed = require("ts-error-translator").parse_errors(message_with_code)
    if #parsed > 0 and parsed[1].improvedError then
        return parsed[1].improvedError.body
    end
    return message
end

local function lsp_setup_handlers()
    local register_capability_handler = vim.lsp.handlers[methods.client_registerCapability]
    vim.lsp.handlers[methods.client_registerCapability] = function(err, result, ctx)
        local client = vim.lsp.get_client_by_id(ctx.client_id)
        if client then
            for _, registration in pairs(result.registrations) do
                local method = registration.method
                if LSP_METHODS[method] then
                    for buffer in pairs(client.attached_buffers) do
                        lsp_setup_method(client, buffer, method)
                    end
                end
            end
        end
        return register_capability_handler(err, result, ctx)
    end

    local translate_servers = { "tsc", "vtsls" }

    local function wrap_diagnostic_handler(method, get_diagnostics)
        local handler = vim.lsp.handlers[method]

        vim.lsp.handlers[method] = function(err, result, ctx, config)
            local client = vim.lsp.get_client_by_id(ctx.client_id)

            if result and client and vim.tbl_contains(translate_servers, client.name) then
                for _, diag in ipairs(get_diagnostics(result) or {}) do
                    if diag.message then
                        diag.message = translate_diagnostic_message(diag.message, diag.code)
                    end
                end
            end

            return handler(err, result, ctx, config)
        end
    end

    -- vtsls pushes its diagnostics, and tsc only answers pull requests.
    wrap_diagnostic_handler(methods.textDocument_publishDiagnostics, function(result)
        return result.diagnostics
    end)
    wrap_diagnostic_handler(methods.textDocument_diagnostic, function(result)
        return result.items
    end)
end

local function lsp_attach_callback(args)
    local bufnr = args.buf

    local client = vim.lsp.get_client_by_id(args.data.client_id)

    if not client then
        return
    end

    local buf_keymap = create_buf_keymap(bufnr)

    buf_keymap("n", "gh", function()
        vim.diagnostic.open_float(0, { scope = "line", source = "always", border = "rounded" })
    end, { desc = "Diagnostic" })

    for method, _ in pairs(LSP_METHODS) do
        if client:supports_method(method, bufnr) then
            lsp_setup_method(client, bufnr, method)
        end
    end
end

local function make_base_config()
    local capabilities = vim.tbl_deep_extend("force", vim.lsp.protocol.make_client_capabilities(), {
        -- https://github.com/Saghen/blink.cmp/blob/main/lua/blink/cmp/sources/lib/init.lua
        textDocument = {
            completion = {
                completionItem = {
                    snippetSupport = true,
                    commitCharactersSupport = false, -- todo:
                    documentationFormat = { "markdown", "plaintext" },
                    deprecatedSupport = true,
                    preselectSupport = false, -- todo:
                    tagSupport = { valueSet = { 1 } }, -- deprecated
                    insertReplaceSupport = true, -- todo:
                    resolveSupport = {
                        properties = {
                            "documentation",
                            "detail",
                            "additionalTextEdits",
                            "command",
                            "data",
                            -- todo: support more properties? should test if it improves latency
                        },
                    },
                    insertTextModeSupport = {
                        -- todo: support adjustIndentation
                        valueSet = { 1 }, -- asIs
                    },
                    labelDetailsSupport = true,
                },
                completionList = {
                    itemDefaults = {
                        "commitCharacters",
                        "editRange",
                        "insertTextFormat",
                        "insertTextMode",
                        "data",
                    },
                },

                contextSupport = true,
                insertTextMode = 1, -- asIs
            },
        },
    }, {
        textDocument = {
            colorProvider = {
                dynamicRegistration = false,
            },
        },
    }, {
        workspace = {
            fileOperations = {
                willRename = true,
                didRename = true,
                willCreate = true,
                didCreate = true,
                willDelete = true,
                didDelete = true,
            },
        },
    }, {
        textDocument = {
            onTypeFormatting = {
                dynamicRegistration = false,
            },
        },
    })

    return {
        capabilities = capabilities,
        flags = { allow_incremental_sync = true, debounce_text_changes = 300 },
    }
end

M.setup = function()
    if vim.g.lsp_configured then
        return
    end

    vim.g.lsp_configured = true

    vim.keymap.set("n", "<leader>Le", "<CMD>lsp enable<CR>", { desc = "LSP Enable" })
    vim.keymap.set("n", "<leader>Ld", "<CMD>lsp disable<CR>", { desc = "LSP Disable" })
    vim.keymap.set("n", "<leader>Lr", "<CMD>lsp restart<CR>", { desc = "LSP Restart" })
    vim.keymap.set("n", "<leader>Ls", "<CMD>lsp stop<CR>", { desc = "LSP Stop" })

    vim.diagnostic.config({
        virtual_text = {
            suffix = function(diag)
                return require("rulebook").hasDocs(diag) and "  " or ""
            end,
        },
        severity_sort = true,
        signs = {
            text = {
                [vim.diagnostic.severity.ERROR] = "",
                [vim.diagnostic.severity.WARN] = "",
                [vim.diagnostic.severity.HINT] = "",
                [vim.diagnostic.severity.INFO] = "",
            },
        },
    })

    lsp_setup_handlers()
    -- This path can run before the plugin event, and LSP progress must not start unseen.
    require("progress").setup()

    vim.api.nvim_create_autocmd("LspAttach", {
        callback = lsp_attach_callback,
    })

    local base_config = make_base_config()
    vim.lsp.config("*", base_config)

    -- With a list, `vim.lsp.enable()` enables nothing if one config file raises an error. So each
    -- server is enabled alone, and a broken file stops only its own server.
    local function enable_server(name)
        local ok, err = pcall(vim.lsp.enable, name)
        if not ok then
            vim.notify(string.format("LSP: cannot enable %s: %s", name, err), vim.log.levels.ERROR)
        end
    end

    local servers = require("peter.lsp.servers")

    for _, name in ipairs(servers.enabled) do
        enable_server(name)
    end

    for name, filetypes in pairs(servers.lazy) do
        vim.api.nvim_create_autocmd("FileType", {
            pattern = filetypes,
            callback = function()
                enable_server(name)
            end,
            once = true,
        })
    end

    -- Stop the language servers 5 minutes after Neovim loses focus. Start them again 5 seconds
    -- after Neovim gets focus back, so that a short focus change does not restart them.
    local idle_timer = assert(vim.uv.new_timer())
    local suspended = {} ---@type string[]
    local idle_group = vim.api.nvim_create_augroup("_lsp_idle", { clear = true })

    vim.api.nvim_create_autocmd("FocusLost", {
        group = idle_group,
        callback = function()
            if #suspended > 0 then
                -- Cancel a pending restart.
                idle_timer:stop()
                return
            end
            idle_timer:start(
                5 * 60 * 1000,
                0,
                vim.schedule_wrap(function()
                    for _, client in ipairs(vim.lsp.get_clients()) do
                        if vim.lsp.is_enabled(client.name) and not vim.list_contains(suspended, client.name) then
                            table.insert(suspended, client.name)
                        end
                    end
                    vim.lsp.enable(suspended, false)
                end)
            )
        end,
        desc = "Stop language servers when idle",
    })

    vim.api.nvim_create_autocmd("FocusGained", {
        group = idle_group,
        callback = function()
            if #suspended == 0 then
                -- Cancel a pending stop.
                idle_timer:stop()
                return
            end
            idle_timer:start(
                5 * 1000,
                0,
                vim.schedule_wrap(function()
                    for _, name in ipairs(suspended) do
                        enable_server(name)
                    end
                    suspended = {}
                end)
            )
        end,
        desc = "Restart language servers that idle stopped",
    })
end

return M
