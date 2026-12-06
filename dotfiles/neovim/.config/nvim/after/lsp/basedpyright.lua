-- https://docs.basedpyright.com/latest/configuration/language-server-settings/
local util = require("peter.lsp.util")

---@type vim.lsp.Config
return {
    settings = {
        basedpyright = {
            analysis = {
                autoImportCompletions = true,
                autoSearchPaths = true,
                diagnosticMode = "workspace",
                useLibraryCodeForTypes = true,
                typeCheckingMode = "off",
                ignore = { "*" },
                diagnosticSeverityOverrides = {
                    reportGeneralTypeIssues = "information",
                },
                inlayHints = {
                    variableTypes = true,
                    callArgumentNames = true,
                    functionReturnTypes = true,
                    genericTypes = true,
                },
            },
        },
    },
    -- An `on_attach` here replaces the nvim-lspconfig callback that creates
    -- `:LspPyrightOrganizeImports`, so the helper puts that callback first.
    on_attach = util.with_base_on_attach("basedpyright", function(client, bufnr)
        vim.keymap.set("n", "gro", "<CMD>LspPyrightOrganizeImports<CR>", { buffer = bufnr, desc = "Organize Imports" })
        util.disable_capabilities_for_server(client)
        -- util.check_basedpyright_deprecation()
    end),
}
