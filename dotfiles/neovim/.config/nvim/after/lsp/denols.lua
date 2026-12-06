-- https://docs.deno.com/runtime/reference/lsp_integration/
---@type vim.lsp.Config
return {
    settings = {
        deno = {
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
    -- An `on_attach` here replaces the nvim-lspconfig callback that creates `:LspDenolsCache`, so
    -- the helper puts that callback first.
    on_attach = require("peter.lsp.util").with_base_on_attach("denols", function(client, bufnr)
        vim.api.nvim_buf_create_user_command(bufnr, "DenoOrganizeImports", function()
            vim.lsp.buf.code_action({
                context = { only = { "source.organizeImports" } },
                apply = true,
            })
        end, { desc = "Organize Imports" })

        vim.keymap.set("n", "gro", "<CMD>DenoOrganizeImports<CR>", { buffer = bufnr, desc = "Organize Imports" })
    end),
}
