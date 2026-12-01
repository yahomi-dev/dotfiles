-- インストールと更新の後に、ビルドが必要なプラグインをビルドする
-- ロックファイルからのインストールでも実行されるように、vim.pack.add より前に登録する
vim.api.nvim_create_autocmd('PackChanged', {
  callback = function(ev)
    local name, kind = ev.data.spec.name, ev.data.kind
    if name ~= 'telescope-fzf-native.nvim' or (kind ~= 'install' and kind ~= 'update') then
      return
    end
    -- 同じ起動の中で拡張を読み込めるように、ビルドの完了を待つ
    local ok, result = pcall(function()
      return vim.system({ 'make' }, { cwd = ev.data.path, text = true }):wait()
    end)
    if not ok or result.code ~= 0 then
      local detail = ok and result.stderr or tostring(result)
      vim.notify('telescope-fzf-native: make failed\n' .. detail, vim.log.levels.WARN)
    end
  end,
})

vim.pack.add {
  -- 依存ライブラリ
  'https://github.com/nvim-lua/plenary.nvim',
  'https://github.com/nvim-tree/nvim-web-devicons',

  -- UI 改善
  'https://github.com/stevearc/dressing.nvim',

  -- 編集補助
  'https://github.com/folke/ts-comments.nvim',
  'https://github.com/windwp/nvim-autopairs',
  'https://github.com/machakann/vim-sandwich',
  'https://github.com/lukas-reineke/indent-blankline.nvim',
  'https://github.com/echasnovski/mini.align',

  -- Telescope 高速化 (ビルドは上の PackChanged のフックで実行する)
  'https://github.com/nvim-telescope/telescope-fzf-native.nvim',

  -- LSP
  'https://github.com/neovim/nvim-lspconfig',
  'https://github.com/williamboman/mason.nvim',
  'https://github.com/williamboman/mason-lspconfig.nvim',

  -- TreeSitter（main ブランチ必須）
  { src = 'https://github.com/nvim-treesitter/nvim-treesitter', version = 'main' },

  -- 補完
  'https://github.com/rafamadriz/friendly-snippets',
  -- main は V2 の開発版で blink.lib が必須なので、v1 のリリースに固定する
  { src = 'https://github.com/saghen/blink.cmp', version = vim.version.range('1.*') },

  -- カラースキーム
  'https://github.com/catppuccin/nvim',

  -- UI
  'https://github.com/nvim-lualine/lualine.nvim',
  'https://github.com/stevearc/oil.nvim',

  -- ファイラー（fern）
  'https://github.com/lambdalisue/vim-fern',
  'https://github.com/lambdalisue/vim-nerdfont',
  'https://github.com/lambdalisue/vim-fern-renderer-nerdfont',
  'https://github.com/lambdalisue/vim-glyph-palette',
  'https://github.com/nvim-telescope/telescope.nvim',
  'https://github.com/lewis6991/gitsigns.nvim',
  'https://github.com/echasnovski/mini.map',
  'https://github.com/stevearc/conform.nvim',
}

-- プラグインが存在するときだけ設定を読み込む
local function safe_require(mod)
  local ok, err = pcall(require, mod)
  if not ok then
    vim.notify('Failed to load ' .. mod .. ': ' .. err, vim.log.levels.WARN)
  end
end

safe_require('plugins.config.catppuccin')
safe_require('plugins.config.blink')
safe_require('plugins.config.lualine')
safe_require('plugins.config.oil')
safe_require('plugins.config.fern')
safe_require('plugins.config.telescope')
safe_require('plugins.config.gitsigns')
safe_require('plugins.config.minimap')
safe_require('plugins.config.conform')

-- ts-comments は setup のみ（設定ファイル不要）
local ok_tsc = pcall(require, 'ts-comments')
if ok_tsc then
  require('ts-comments').setup {}
end

safe_require('plugins.config.dressing')
safe_require('plugins.config.autopairs')
safe_require('plugins.config.ibl')
safe_require('plugins.config.mini-align')
safe_require('plugins.config.notes')
