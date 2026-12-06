-- https://github.com/eclipse-jdtls/eclipse.jdt.ls/wiki/Running-the-JAVA-LS-server-from-the-command-line#initialize-request
---@type vim.lsp.Config
return {
    settings = {
        java = {
            inlayHints = {
                parameterNames = {
                    enabled = "all",
                },
            },
        },
    },
}
