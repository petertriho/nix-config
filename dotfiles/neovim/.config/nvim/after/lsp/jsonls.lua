local sc = require("schema-companion")

---@type vim.lsp.Config
return sc.setup_client(
    sc.adapters.jsonls.setup({
        sources = {
            sc.sources.lsp.setup(),
            sc.sources.none.setup(),
        },
    }),
    {
        init_options = {
            provideFormatter = false,
        },
        settings = {
            json = {
                validate = { enable = true },
                schemas = require("schemastore").json.schemas(),
            },
        },
    }
)
