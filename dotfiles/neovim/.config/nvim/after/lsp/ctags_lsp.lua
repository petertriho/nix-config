local filetypes = require("peter.core.filetypes").ctags

---@type vim.lsp.Config
return {
    cmd = { "ctags-lsp", "--languages", table.concat(filetypes, ",") },
    filetypes = filetypes,
}
