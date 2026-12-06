---@type vim.lsp.Config
return {
    settings = {
        bashIde = {
            -- nvim-lint runs shellcheck. An empty path stops the server from running it again.
            shellcheckPath = "",
        },
    },
}
