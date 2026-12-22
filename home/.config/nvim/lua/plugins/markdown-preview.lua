return {
    "iamcco/markdown-preview.nvim",
    cmd = { "MarkdownPreview", "MarkdownPreviewStop", "MarkdownPreviewToggle" },
    ft = { "markdown", "markdown.mdx", "rmd", "quarto" },
    build = "cd app && ./install.sh",
    init = function()
        vim.g.mkdp_filetypes = { "markdown", "markdown.mdx", "rmd", "quarto" }

        -- No abrir el navegador automáticamente: se lanza con <leader>mp
        vim.g.mkdp_auto_start = 0
        vim.g.mkdp_auto_close = 0
        vim.g.mkdp_refresh_slow = 0
        vim.g.mkdp_command_for_global = 0
        vim.g.mkdp_theme = "dark"
        vim.g.mkdp_combine_preview = 1
        vim.g.mkdp_combine_preview_auto_refresh = 1

        -- Abrir una ventana nueva del navegador para poder ponerla al lado
        vim.cmd([[
            function! MkdpOpenBrowser(url) abort
                if executable('helium-browser')
                    call jobstart(['helium-browser', '--new-window', a:url], {'detach': v:true})
                elseif executable('firefox')
                    call jobstart(['firefox', '--new-window', a:url], {'detach': v:true})
                else
                    call jobstart(['xdg-open', a:url], {'detach': v:true})
                endif
            endfunction
        ]])
        vim.g.mkdp_browserfunc = "MkdpOpenBrowser"

        vim.g.mkdp_preview_options = {
            mkit = {},
            katex = {},
            uml = {},
            maid = {},
            disable_sync_scroll = 0,
            sync_scroll_type = "middle",
            hide_yaml_meta = 1,
            sequence_diagrams = {},
            flowchart_diagrams = {},
            content_editable = false,
            disable_filename = 1,
            toc = {},
        }
    end,
    config = function()
        local function set_markdown_keymap(buf)
            vim.keymap.set("n", "<localleader>mp", "<cmd>MarkdownPreviewToggle<CR>", {
                buffer = buf,
                desc = "Markdown: previsualizar en el navegador",
            })
        end

        vim.api.nvim_create_autocmd("FileType", {
            pattern = { "markdown", "markdown.mdx", "rmd", "quarto" },
            callback = function(args)
                set_markdown_keymap(args.buf)
            end,
        })

        if vim.tbl_contains({ "markdown", "markdown.mdx", "rmd", "quarto" }, vim.bo.filetype) then
            set_markdown_keymap(vim.api.nvim_get_current_buf())
        end
    end,
}
