----------------------------------------------------------------------------------
--      __              __    _           ___                    __             --
--     / /_____  __  __/ /_  (_)___  ____/ (_)___  ____ ______  / /_  ______ _  --
--    / //_/ _ \/ / / / __ \/ / __ \/ __  / / __ \/ __ `/ ___/ / / / / / __ `/  --
--   / ,< /  __/ /_/ / /_/ / / / / / /_/ / / / / / /_/ (__  ) / / /_/ / /_/ /   --
--  /_/|_|\___/\__, /_.___/_/_/ /_/\__,_/_/_/ /_/\__, /____(_)_/\__,_/\__,_/    --
--            /____/                            /____/                          --
--                                                                              --
----------------------------------------------------------------------------------

local map = vim.api.nvim_set_keymap
local opts = { noremap = true, silent = true }
local vimap = vim.keymap.set

-- Default confs --

vim.api.nvim_set_keymap('n', '<C-k>', ':execute "normal! Gzz"<CR>', { noremap = true, silent = true }) -- Moves the cursor to the last line and centers it in the window

vim.api.nvim_set_keymap('i', 'jk', '<Esc>', { noremap = true})


----------------
-- Lsp Config --
----------------

vimap("n", "<leader>la", vim.lsp.buf.code_action,
  { desc = "LSP: code action", noremap = true, silent = true })

vimap("n", "<leader>lh", vim.lsp.buf.hover,
    { desc = "LSP: hover (doc or sign)", noremap = true, silent = true })

vimap("n", "<leader>ld", vim.lsp.buf.definition,
    { desc = "LSP: definition", noremap = true, silent = true })


vim.keymap.set('n', '<leader>lf', vim.diagnostic.open_float, { desc = "LSP: mostrar diagnóstico (float)", noremap=true, silent=true })



-----------------
-- Barbar.nvim --
-----------------

-- Move to previous/next
map("n", "<A-Left>", "<Cmd>BufferPrevious<CR>", opts)
map("n", "<A-Right>", "<Cmd>BufferNext<CR>", opts)

-- Re-order to previous/next
map('n', '<A-,>', '<Cmd>BufferMovePrevious<CR>', opts)
map('n', '<A-.>', '<Cmd>BufferMoveNext<CR>', opts)

-- Pin/Unpin Buffer 
map('n', '<A-p>', '<Cmd>BufferPin<CR>', opts)

-- Close Buffer 
map('n', '<A-c>', '<Cmd>BufferClose<CR>', opts)

---------------
-- Telescope.nvim --
---------------
local builtin = require("telescope.builtin")

-- Open file browser with the path of the current buffer 
vim.keymap.set("n", "<leader>fb", function()
  require("telescope").extensions.file_browser.file_browser({
    path = vim.fn.expand("%:p:h"),
    select_buffer = true,
  })
end, { desc = "Telescope: file browser with the path of the current buffer" })

vimap("n", "<leader>fg", builtin.live_grep,   { desc = "Telescope: grep with the actual path" })

vim.keymap.set("n", "<leader>fv", function()
    builtin.current_buffer_fuzzy_find()
end, { desc = "Telescope fuzzy find in actual buffer" })


vim.keymap.set("v", "<C-c>", '"+y', { noremap = true, silent = true })


-- Insert-mode Ctrl-B to create **bold** in md files
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "markdown", "md" },
  callback = function(ctx)
    vim.keymap.set('i', '<C-b>', '****<Left><Left>', {
      buffer = ctx.buf,
      desc = "Insert markdown bold ** **",
      noremap = true,
      silent = true,
    })
  end,
})


