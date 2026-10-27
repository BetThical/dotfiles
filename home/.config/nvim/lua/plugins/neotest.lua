return {
  "nvim-neotest/neotest",
  dependencies = {
    "nvim-neotest/nvim-nio",
    "nvim-lua/plenary.nvim",
    "antoinemadec/FixCursorHold.nvim",
    "nvim-treesitter/nvim-treesitter",
    "rcasia/neotest-java",
    "nvim-neotest/neotest-plenary",
    "nvim-neotest/neotest-vim-test",
  },
  keys = {
    { "<leader>Tn", function() require("neotest").run.run() end, desc = "Tests: nearest" },
    { "<leader>Tf", function() require("neotest").run.run(vim.fn.expand("%")) end, desc = "Tests: file" },
    { "<leader>Ta", function() require("neotest").run.run(vim.loop.cwd()) end, desc = "Tests: all" },
    { "<leader>Ts", function() require("neotest").run.stop() end, desc = "Tests: stop" },
    { "<leader>To", function() require("neotest").output_panel.toggle() end, desc = "Tests: output panel" },
    { "<leader>TT", function() require("neotest").summary.toggle() end, desc = "Tests: summary" },
  },
  config = function()
    require("neotest").setup({
      adapters = {
        require("neotest-java")({}),
        require("neotest-plenary"),
        require("neotest-vim-test")({
          ignore_file_types = { "python", "vim", "lua" },
        }),
      },
    })
  end,
}
