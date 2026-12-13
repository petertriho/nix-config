return {
    "nmac427/guess-indent.nvim",
    -- Load before the first BufReadPost so its own BufReadPost autocmd runs for the first file.
    event = { "BufReadPre", "BufNewFile" },
    opts = {},
}
