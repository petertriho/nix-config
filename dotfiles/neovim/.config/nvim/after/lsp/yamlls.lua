local sc = require("schema-companion")

---@type vim.lsp.Config
return sc.setup_client(
    sc.adapters.yamlls.setup({
        sources = {
            sc.sources.lsp.setup(),
            sc.sources.none.setup(),
        },
    })
    -- {
    --     settings = {
    --         yaml = {
    --             schemaStore = {
    --                 enable = false,
    --                 url = "",
    --             },
    --             schemas = require("schemastore").yaml.schemas(),
    --         },
    --     },
    -- }
)
