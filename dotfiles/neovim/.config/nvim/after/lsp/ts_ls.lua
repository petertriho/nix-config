-- https://github.com/microsoft/TypeScript/blob/release-6.0/src/server/protocol.ts (search for InlayHintsOptions)
---@type vim.lsp.Config
return {
    settings = {
        typescript = {
            inlayHints = {
                parameterNames = { enabled = "all" },
                parameterTypes = { enabled = true },
                variableTypes = { enabled = true },
                propertyDeclarationTypes = { enabled = true },
                functionLikeReturnTypes = { enabled = true },
                enumMemberValues = { enabled = true },
            },
        },
        javascript = {
            inlayHints = {
                parameterNames = { enabled = "all" },
                parameterTypes = { enabled = true },
                variableTypes = { enabled = true },
                propertyDeclarationTypes = { enabled = true },
                functionLikeReturnTypes = { enabled = true },
                enumMemberValues = { enabled = true },
            },
        },
    },
    -- An `on_attach` here replaces the nvim-lspconfig callback that creates
    -- `:LspTypescriptSourceAction`, so the helper puts that callback first.
    on_attach = require("peter.lsp.util").with_base_on_attach("ts_ls", function(client, bufnr)
        vim.api.nvim_buf_create_user_command(bufnr, "TSServerOrganizeImports", function()
            client:exec_cmd({
                command = "_typescript.organizeImports",
                arguments = { vim.api.nvim_buf_get_name(0) },
            })
        end, { desc = "Organize Imports" })

        vim.keymap.set("n", "gro", "<CMD>TSServerOrganizeImports<CR>", { buffer = bufnr, desc = "Organize Imports" })
    end),
}
