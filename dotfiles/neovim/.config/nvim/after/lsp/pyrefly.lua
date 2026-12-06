-- https://pyrefly.org/en/docs/IDE/

-- pyrefly registers each batch of file watchers under one ID, and Neovim cancels the earlier
-- registration when an ID repeats. That drops the `**/*.py` watcher, so each batch gets its own ID.
local function make_unique_file_watcher_handlers()
    local watched_files_method = "workspace/didChangeWatchedFiles"
    local issued_ids = {} -- [client_id][server_id] = IDs given to Neovim
    local next_suffix = 0

    return {
        ["client/registerCapability"] = function(err, result, ctx, config)
            issued_ids[ctx.client_id] = issued_ids[ctx.client_id] or {}
            local client_ids = issued_ids[ctx.client_id]

            for _, registration in ipairs(result.registrations) do
                if registration.method == watched_files_method then
                    next_suffix = next_suffix + 1
                    local unique_id = registration.id .. "#" .. next_suffix
                    client_ids[registration.id] = client_ids[registration.id] or {}
                    table.insert(client_ids[registration.id], unique_id)
                    registration.id = unique_id
                end
            end

            return vim.lsp.handlers["client/registerCapability"](err, result, ctx, config)
        end,
        ["client/unregisterCapability"] = function(err, result, ctx, config)
            local client_ids = issued_ids[ctx.client_id] or {}
            local unregistrations = {}

            -- The LSP specification spells this field "unregisterations".
            for _, unregistration in ipairs(result.unregisterations) do
                local unique_ids = client_ids[unregistration.id]
                if unregistration.method == watched_files_method and unique_ids then
                    for _, unique_id in ipairs(unique_ids) do
                        table.insert(unregistrations, { id = unique_id, method = unregistration.method })
                    end
                    client_ids[unregistration.id] = nil
                else
                    table.insert(unregistrations, unregistration)
                end
            end
            result.unregisterations = unregistrations

            return vim.lsp.handlers["client/unregisterCapability"](err, result, ctx, config)
        end,
    }
end

---@type vim.lsp.Config
return {
    capabilities = {
        workspace = {
            didChangeWatchedFiles = {
                -- Neovim leaves this off on Linux, and pyrefly cannot see edits made outside
                -- the editor without it.
                dynamicRegistration = true,
            },
        },
    },
    handlers = make_unique_file_watcher_handlers(),
    init_options = {
        pyrefly = {
            typeCheckingMode = "default",
        },
    },
    settings = {
        python = {
            analysis = {
                inlayHints = {
                    variableTypes = true,
                    functionReturnTypes = true,
                    callArgumentNames = "all",
                },
            },
        },
    },
    on_attach = function(client, bufnr)
        require("peter.lsp.util").disable_capabilities_for_server(client)
    end,
}
