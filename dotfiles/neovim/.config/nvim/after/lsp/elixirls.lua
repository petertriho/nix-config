-- https://github.com/elixir-lsp/elixir-ls#elixirls-configuration-settings
---@type vim.lsp.Config
return {
    cmd = { "elixir-ls" },
    settings = {
        elixirLS = {
            enableInlayHints = true,
        },
    },
}
