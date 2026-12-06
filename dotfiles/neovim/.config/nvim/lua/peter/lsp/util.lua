-- Python LSP Capability Management
-- This tracks which capabilities each Python LSP server provides and which one should be active.
--
-- Capability format:
--   [capability_name] = {
--     active = "server_name",     -- Which server should handle this capability
--     basedpyright = true/false,  -- Does basedpyright support this?
--     pyrefly = true/false,       -- Does pyrefly support this?
--     ruff = true/false,          -- Does ruff support this?
--     ty = true/false,            -- Does ty support this?
--   }

-- NOTE: pyrefly only sees edits to another file after that file is saved, so go to definition can
-- land on an old line until then. This is intended upstream: https://github.com/meta/pyrefly/issues/5005
local python_lsp_capabilities = {
    callHierarchyProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = false,
    },
    codeActionProvider = {
        active = "multiple",
        basedpyright = true, -- organizeImports
        pyrefly = true, -- quickfix, refactor.extract
        ruff = true, -- quickfix, fixAll, organizeImports
        ty = true, -- quickfix
    },
    completionProvider = {
        active = "multiple",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    declarationProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    definitionProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    documentHighlightProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    documentSymbolProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    foldingRangeProvider = {
        active = "pyrefly",
        basedpyright = false,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    hoverProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = true, -- rule documentation
        ty = true,
    },
    implementationProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = false,
    },
    inlayHintProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    referencesProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    renameProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    semanticTokensProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    signatureHelpProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    typeDefinitionProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    workspaceSymbolProvider = {
        active = "pyrefly",
        basedpyright = true,
        pyrefly = true,
        ruff = false,
        ty = true,
    },
    documentFormattingProvider = {
        active = "pyrefly",
        basedpyright = false,
        pyrefly = false,
        ruff = false,
        ty = false,
    },
    documentRangeFormattingProvider = {
        active = "pyrefly",
        basedpyright = false,
        pyrefly = false,
        ruff = false,
        ty = false,
    },
}

-- Track which servers have been validated (once per Neovim session)
local validated_servers = {}

-- Helper function to validate server capabilities against our configuration
local function validate_server_capabilities(client)
    -- Only validate once per server per Neovim session
    if validated_servers[client.name] then
        return
    end
    validated_servers[client.name] = true

    local mismatches = {
        unexpected = {}, -- Server has capability but we marked it as false
        missing = {}, -- Server lacks capability but we marked it as true
    }

    for capability, config in pairs(python_lsp_capabilities) do
        local expected = config[client.name]
        local actual = client.server_capabilities[capability]

        -- Check for mismatches
        if expected == true and not actual then
            table.insert(mismatches.missing, capability)
        elseif expected == false and actual then
            table.insert(mismatches.unexpected, capability)
        end
    end

    -- Report mismatches
    if #mismatches.unexpected > 0 then
        vim.notify(
            string.format(
                "⚠️  %s: NEW capabilities detected (update config):\n  %s",
                client.name,
                table.concat(mismatches.unexpected, "\n  ")
            ),
            vim.log.levels.WARN
        )
    end

    if #mismatches.missing > 0 then
        vim.notify(
            string.format(
                "⚠️  %s: REMOVED capabilities detected (update config):\n  %s",
                client.name,
                table.concat(mismatches.missing, "\n  ")
            ),
            vim.log.levels.WARN
        )
    end

    return mismatches
end

-- Helper function to disable capabilities for a server based on the active configuration
local function disable_capabilities_for_server(client)
    -- First validate the capabilities (only runs once per server per session)
    validate_server_capabilities(client)

    local disabled = {}
    for capability, config in pairs(python_lsp_capabilities) do
        -- If this server supports the capability but it's not the active one, disable it
        if config[client.name] and config.active ~= client.name and config.active ~= "multiple" then
            client.server_capabilities[capability] = false
            table.insert(disabled, capability)
        end
    end
    return disabled
end

-- Check if basedpyright can be deprecated
local function check_basedpyright_deprecation()
    local basedpyright_still_needed = {}
    for capability, config in pairs(python_lsp_capabilities) do
        if config.active == "basedpyright" then
            table.insert(basedpyright_still_needed, capability)
        end
    end

    if #basedpyright_still_needed == 0 then
        vim.notify("🎉 basedpyright can now be deprecated! All capabilities have been migrated.", vim.log.levels.INFO)
        return true
    else
        vim.notify(
            string.format("basedpyright still needed for: %s", table.concat(basedpyright_still_needed, ", ")),
            vim.log.levels.DEBUG
        )
        return false
    end
end

-- Neovim replaces a list when it merges configs, so an `on_attach` list in `after/lsp/` drops the
-- nvim-lspconfig callback. A file in `after/lsp/` cannot read `vim.lsp.config.<name>`, because that
-- resolves the same file again and overflows the stack. So this runs the other files instead.
local function with_base_on_attach(name, on_attach)
    -- Running the caller's own file would recurse. `~/.config/nvim` is a symlink, so compare real paths.
    local own = vim.uv.fs_realpath(vim.fs.joinpath(vim.fn.stdpath("config"), "after", "lsp", name .. ".lua"))
    local base
    for _, path in ipairs(vim.api.nvim_get_runtime_file(("lsp/%s.lua"):format(name), true)) do
        if vim.uv.fs_realpath(path) ~= own then
            local config = dofile(path)
            -- The last file wins, as in the Neovim merge.
            if type(config) == "table" and config.on_attach then
                base = config.on_attach
            end
        end
    end

    local callbacks = type(base) == "table" and vim.list_slice(base) or { base }
    table.insert(callbacks, on_attach)
    return callbacks
end

return {
    check_basedpyright_deprecation = check_basedpyright_deprecation,
    disable_capabilities_for_server = disable_capabilities_for_server,
    with_base_on_attach = with_base_on_attach,
}
