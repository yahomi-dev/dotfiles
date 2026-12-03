-- 終了時に、実行中の整形の完了を待つ上限
local EXIT_TIMEOUT_MS = 3000

-- バッファのパスを含むプロジェクトのうち、最も深いプロジェクトの設定を返す
local function find_project(buf_path, projects)
  local best_root, best_config
  for project_root, config in pairs(projects) do
    -- キーの末尾のスラッシュの有無に関係なく、パスの区切りで一致させる
    local root = project_root:gsub('/+$', '')
    local inside = buf_path == root or vim.startswith(buf_path, root .. '/')
    if inside and (not best_root or #root > #best_root) then
      best_root, best_config = root, config
    end
  end
  return best_config
end

require('conform').setup {
  formatters_by_ft = {
    lua = { 'stylua' },
    typescript = { 'biome' },
    javascript = { 'biome' },
    typescriptreact = { 'biome' },
    javascriptreact = { 'biome' },
    json = { 'biome' },
    jsonc = { 'biome' },
    html = { 'biome' },
    css = { 'biome' },
  },

  -- 保存の後に非同期で整形し、整形の完了後にもう一度保存する
  format_after_save = function(bufnr)
    local buf_path = vim.api.nvim_buf_get_name(bufnr)
    if buf_path == '' then
      return nil
    end

    local ft = vim.bo[bufnr].filetype
    local ok, projects = pcall(require, 'config.formatter_projects')

    local config = ok and find_project(buf_path, projects) or nil

    if config then
      if not config.enabled then
        return nil
      end
      if config.formatters_by_ft and config.formatters_by_ft[ft] then
        return {
          timeout_ms = EXIT_TIMEOUT_MS,
          lsp_format = 'fallback',
          formatters = config.formatters_by_ft[ft],
        }
      end
    end

    return { timeout_ms = EXIT_TIMEOUT_MS, lsp_format = 'fallback' }
  end,
}

-- 手動フォーマット
vim.keymap.set({ 'n', 'v' }, '<leader>fm', function()
  require('conform').format { async = true, lsp_format = 'fallback' }
end, { desc = 'Format buffer' })

-- フォーマットせずに保存
vim.keymap.set('n', '<leader>W', '<cmd>noautocmd w<CR>', { desc = 'Save without format' })
