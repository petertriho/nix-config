-- https://docs.astral.sh/ty/reference/editor-settings/
---@type vim.lsp.Config
return {
    settings = {
        ty = {
            inlayHints = {
                variableTypes = true,
                callArgumentNames = true,
            },
        },
    },
    on_attach = function(client, bufnr)
        require("peter.lsp.util").disable_capabilities_for_server(client)
    end,
}
