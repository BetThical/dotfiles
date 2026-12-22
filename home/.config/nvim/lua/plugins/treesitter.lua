return {
    "nvim-treesitter/nvim-treesitter",
    build = ":TSUpdate",
    config = function()
        local configs = require("nvim-treesitter.configs")
        configs.setup({
            ensure_installed = { "lua", "c", "markdown", "markdown_inline", "html", "yaml", "java" },
            highlight = {
                enable = true,
                disable = { "latex" },
            },
            indent = { enable = true },
        })

        -- Neovim 0.12 pasa las capturas de las directivas como listas de nodos,
        -- pero nvim-treesitter (rama master) todavía espera un único nodo.
        -- Esto rompía el render de bloques de código en Markdown.
        local function get_capture_node(match, capture_id)
            local capture = match[capture_id]
            if type(capture) == "table" then
                return capture[1]
            end
            return capture
        end

        local query = require("vim.treesitter.query")
        local language_aliases = {
            ex = "elixir",
            pl = "perl",
            sh = "bash",
            uxn = "uxntal",
            ts = "typescript",
        }
        local mimetypes = {
            importmap = "json",
            module = "javascript",
            ["application/ecmascript"] = "javascript",
            ["text/ecmascript"] = "javascript",
        }

        query.add_directive("set-lang-from-info-string!", function(match, _, bufnr, pred, metadata)
            local node = get_capture_node(match, pred[2])
            if not node then
                return
            end

            local alias = vim.treesitter.get_node_text(node, bufnr):lower()
            metadata["injection.language"] = vim.filetype.match({ filename = "a." .. alias })
                or language_aliases[alias]
                or alias
        end, { force = true })

        query.add_directive("set-lang-from-mimetype!", function(match, _, bufnr, pred, metadata)
            local node = get_capture_node(match, pred[2])
            if not node then
                return
            end

            local mimetype = vim.treesitter.get_node_text(node, bufnr)
            local language = mimetypes[mimetype]
            if not language then
                local parts = vim.split(mimetype, "/", {})
                language = parts[#parts]
            end
            metadata["injection.language"] = language
        end, { force = true })
    end,
}
