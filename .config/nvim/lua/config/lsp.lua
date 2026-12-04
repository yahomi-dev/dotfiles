local servers = {
  'vtsls',
  'html',
  'cssls',
  'lua_ls',
  'biome',
  'tailwindcss',
  'jsonls',
  'ty',
  'ruff',
}

require('mason').setup()
require('mason-lspconfig').setup { ensure_installed = servers }

-- blink.cmp の capabilities を全サーバにグローバル適用
local ok, blink = pcall(require, 'blink.cmp')
if ok then
  vim.lsp.config('*', {
    capabilities = blink.get_lsp_capabilities(vim.lsp.protocol.make_client_capabilities()),
  })
end

-- 個別設定
vim.lsp.config('lua_ls', {
  settings = {
    Lua = {
      runtime = { version = 'LuaJIT' },
      diagnostics = { globals = { 'vim' } },
      workspace = { checkThirdParty = false },
    },
  },
})

vim.lsp.config('vtsls', {
  settings = {
    typescript = {
      updateImportsOnFileMove = { enabled = 'always' },
    },
  },
})

vim.lsp.config('jsonls', {
  settings = {
    json = {
      validate = { enable = true },
    },
  },
})

-- ホーム直下にロックファイルや biome.json があると、lspconfig の root_dir がホームを返し、Biome がホーム以下を走査する
-- ルートがホームのときは接続しない
local home = vim.uv.os_homedir()
local biome_root_dir = vim.lsp.config.biome.root_dir
vim.lsp.config('biome', {
  root_dir = function(bufnr, on_dir)
    biome_root_dir(bufnr, function(root)
      if root ~= home then
        on_dir(root)
      end
    end)
  end,
})

-- ルートの目印が無いファイルでは、ty が Neovim の作業ディレクトリ以下を走査する
-- ファイルの実在するディレクトリをルートにし、ルートがホームのときは接続しない
local ty_root_markers = vim.lsp.config.ty.root_markers
vim.lsp.config('ty', {
  root_dir = function(bufnr, on_dir)
    local root = vim.fs.root(bufnr, ty_root_markers)
    local name = vim.api.nvim_buf_get_name(bufnr)
    if not root and name ~= '' and vim.bo[bufnr].buftype == '' then
      local dir = vim.fs.dirname(name)
      if vim.fn.isdirectory(dir) == 1 then
        root = dir
      end
    end
    if root and root ~= home then
      on_dir(root)
    end
  end,
})

-- インレイヒント有効化
vim.lsp.inlay_hint.enable(true)

-- 診断設定
vim.diagnostic.config {
  virtual_text = true,
  signs = true,
  underline = true,
  update_in_insert = false,
  severity_sort = true,
}

if next(servers) then
  vim.lsp.enable(servers)
end
