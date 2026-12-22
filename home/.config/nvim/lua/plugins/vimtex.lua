return {
    "lervag/vimtex",
    init = function()
        -- Detectar los .tex como LaTeX (y no como plain TeX)
        vim.g.tex_flavor = "latex"

        -- Visor: Zathura (recarga el PDF automáticamente y soporta synctex)
        vim.g.vimtex_view_method = "zathura"
        vim.g.vimtex_view_automatic = 1
        vim.g.vimtex_view_forward_search_on_start = 1

        -- Compilación continua: latexmk -pvc recompila al guardar el archivo
        vim.g.vimtex_compiler_method = "latexmk"
        vim.g.vimtex_compiler_latexmk = {
            continuous = 1,
            callback = 1,
            options = {
                "-verbose",
                "-file-line-error",
                "-synctex=1",
                "-interaction=nonstopmode",
            },
        }
    end,
    config = function()
        -- Aviso claro si falta el compilador (paquete texlive-binextra)
        vim.api.nvim_create_autocmd("FileType", {
            pattern = { "tex", "plaintex" },
            callback = function()
                if vim.fn.executable("latexmk") == 0 then
                    vim.notify_once(
                        "VimTeX: no encuentro 'latexmk'. Instala texlive-binextra "
                            .. "para la compilación en tiempo real.",
                        vim.log.levels.WARN
                    )
                end
            end,
        })
    end,
}
